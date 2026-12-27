using InverterMotorDrive
using Test

const IMD = InverterMotorDrive

# TEST_GROUP selects "Swap", "Devices", "Settings" or "Loop"; the default runs all of them.
const GROUP = get(ENV, "TEST_GROUP", "All")

average(x) = sum(x) / length(x)

"Steady values over the last electrical period, 20 ms to 25 ms, on a grid that resolves the ripple."
function steady(sol)
    m = sol.prob.f.sys
    t = range(0.02, 0.025; length = 50_001)[1:end-1]
    at(v) = sol(t, idxs = v).u
    tau = at(m.motor.tau_em)
    return (; at, m, mean = average(tau), ripple = maximum(tau) - minimum(tau))
end

"Edges of all six gates in the last electrical period."
gate_edges(s) = sum(count(!iszero, diff(s.at(g))) for leg in (s.m.bridge.leg_a, s.m.bridge.leg_b, s.m.bridge.leg_c) for g in (leg.g_up, leg.g_low))

# Torque ripple and inverter loss from scripts/reference.py, which shares no code with the Dyad model
const SIC = Dict(10e3 => (4.202, 133.4), 12e3 => (3.475, 135.2), 16e3 => (2.678, 138.9), 20e3 => (2.184, 142.7))
const IGBT = Dict(10e3 => (4.254, 227.9), 12e3 => (3.557, 236.5), 16e3 => (2.731, 253.9), 20e3 => (2.226, 271.2))
# Phase margin of the q-axis loop from the same script, with an exact delay
const REFERENCE_MARGIN = Dict(10e3 => 53.32, 12e3 => 58.24, 16e3 => 64.52, 20e3 => 68.37)

if GROUP in ("All", "Swap")
    @testset "Swap the averaged bridge for the switching one" begin
        a = IMD.AveragedTransient().sol
        s = IMD.SwitchingTransient().sol
        @test string(a.retcode) == string(s.retcode) == "Success"
        x, y = steady(a), steady(s)
        @test x.mean ≈ 32 rtol = 0.005
        @test abs(y.mean - x.mean) / x.mean < 0.02
        @test x.ripple / x.mean < 0.01
        @test y.ripple / y.mean > 0.10
        @test y.ripple ≈ SIC[10e3][1] rtol = 0.03
        @test gate_edges(y) == 12 * 50
        # Phase currents sum to zero, and the DC power covers the shaft power and the losses
        i = [y.at(v) for v in (y.m.motor.a.i, y.m.motor.b.i, y.m.motor.c.i)]
        @test maximum(abs, sum(i)) < 1e-6
        p_dc = 400 * average(y.at(y.m.bridge.dc_p.i))
        p_shaft = y.mean * 3000 * 2pi / 60
        p_copper = 0.05 * average(sum(abs2.(k) for k in i))
        @test p_dc ≈ p_shaft + p_copper + average(y.at(y.m.bridge.P_cond)) rtol = 0.002
        # Conduction loss by hand: 1.5*R_on*i^2, plus a little for the diodes in the dead time
        by_hand = 1.5 * 19e-3 * average(y.at(y.m.motor.i_d) .^ 2 .+ y.at(y.m.motor.i_q) .^ 2)
        @test by_hand < average(y.at(y.m.bridge.P_cond)) < by_hand + 12
        # Switching loss by hand: mean of |i| over a sine in three phases is 6/pi times its peak
        @test average(y.at(y.m.bridge.P_sw)) ≈ 6 / pi * 10e3 * 3.93e-6 * 65.8 rtol = 0.01
        after = range(4.5e-3, 0.025; length = 20_001)
        @test maximum(hypot.(s(after, idxs = y.m.motor.i_d).u, s(after, idxs = y.m.motor.i_q).u)) < 90
    end
end

if GROUP in ("All", "Devices")
    @testset "Two real devices at four switching frequencies" begin
        for (analysis, reference, energy, within_budget) in ((IMD.SwitchingTransient, SIC, 177e-6 / 45, true), (IMD.IGBTTransient, IGBT, 2.62e-3 / 75, false)), f_sw in (10e3, 12e3, 16e3, 20e3)
            s = steady(analysis(; f_sw).sol)
            ripple, loss = reference[f_sw]
            total = average(s.at(s.m.bridge.P_loss))
            @test s.ripple ≈ ripple rtol = 0.03
            @test total ≈ loss rtol = 0.005
            # Switching loss by hand, from the datasheet energy per ampere
            @test average(s.at(s.m.bridge.P_sw)) ≈ 6 / pi * f_sw * energy * 65.8 rtol = 0.01
            @test (s.ripple / s.mean <= 0.10) == (f_sw >= 16e3)
            @test (total <= 200) == within_budget
            @test gate_edges(s) == 12 * round(Int, 0.005 * f_sw)
        end
    end
    @testset "Conduction voltage of each device at the simulated current" begin
        # Datasheet points at 25 °C. MOSFET: 19 mΩ. IGBT: 1.34 V at 40 A and 1.60 V at 75 A.
        # Diode of the IGBT: 1.25 V at 20 A and 1.80 V at 75 A
        line(i, (i1, v1), (i2, v2)) = v1 + (v2 - v1) * (i - i1) / (i2 - i1)
        for (analysis, forward, diode) in ((IMD.SwitchingTransient, i -> 0.019i, i -> 4.7),
                (IMD.IGBTTransient, i -> line(i, (40, 1.34), (75, 1.60)), i -> line(i, (20, 1.25), (75, 1.80))))
            s = steady(analysis().sol)
            leg = s.m.bridge.leg_a
            i = abs.(s.at(leg.i_out))
            high = i .> 20
            @test maximum(abs, (s.at(leg.v_switch) .- forward.(i))[high]) < 0.01
            @test maximum(abs, (s.at(leg.v_diode) .- diode.(i))[high]) < 0.01
        end
    end
end

if GROUP in ("All", "Settings")
    @testset "The ripple doesn't depend on the solver settings" begin
        for (analysis, f_sw) in ((IMD.SwitchingTransient, 10e3), (IMD.SwitchingTransient, 16e3), (IMD.IGBTTransient, 16e3))
            loose = steady(analysis(; f_sw).sol)
            tight = steady(analysis(; f_sw, abstol = 1e-8, reltol = 1e-8, dtmax = 1e-6).sol)
            @test loose.ripple ≈ tight.ripple rtol = 0.005
            @test loose.mean ≈ tight.mean rtol = 0.0005
            @test average(loose.at(loose.m.bridge.P_loss)) ≈ average(tight.at(tight.m.bridge.P_loss)) rtol = 0.0005
            @test gate_edges(loose) == gate_edges(tight)
        end
    end
end

if GROUP in ("All", "Loop")
    include(joinpath(pkgdir(IMD), "scripts", "margins.jl"))
    @testset "Phase margin of both current loops" begin
        for f_sw in (10e3, 12e3, 16e3, 20e3)
            q, d = (classical_margins(analysis(; f_sw).S)[1] for analysis in (IMD.QLoopMargins, IMD.DLoopMargins))
            @test q ≈ REFERENCE_MARGIN[f_sw] atol = 0.5
            @test d >= q >= 45
        end
    end
    @testset "The sampled controller and the margin model agree on the torque step" begin
        for f_sw in (10e3, 16e3)
            a, c = IMD.AveragedTransient(; f_sw).sol, IMD.CurrentLoopTransient(; f_sw).sol
            t = 4.5e-3:5e-6:0.025
            x, y = a(t, idxs = a.prob.f.sys.motor.i_q).u, c(t, idxs = c.prob.f.sys.motor.i_q).u
            @test maximum(x) ≈ maximum(y) rtol = 0.05
            @test x[end] ≈ y[end] atol = 0.2
            @test sqrt(average(abs2.(x .- y)[t .<= 0.01])) < 3
        end
    end
end
