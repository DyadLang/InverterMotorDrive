using InverterMotorDrive
using Test

const IMD = InverterMotorDrive

# TEST_GROUP selects "Swap", "Frequency", "Settings" or "Loop"; the default runs all of them.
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

# Torque ripple from scripts/reference.py, which shares no code with the Dyad model
const REFERENCE_RIPPLE = Dict(10e3 => 4.200, 12e3 => 3.471, 16e3 => 2.673, 20e3 => 2.179)
# Phase margin of the q-axis loop from the same script, with an exact delay
const REFERENCE_MARGIN = Dict(10e3 => 53.36, 12e3 => 58.28, 16e3 => 64.56, 20e3 => 68.41)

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
        @test y.ripple ≈ REFERENCE_RIPPLE[10e3] rtol = 0.03
        @test gate_edges(y) == 12 * 50
        # Phase currents sum to zero, and the DC power covers the shaft power and the losses
        i = [y.at(v) for v in (y.m.motor.a.i, y.m.motor.b.i, y.m.motor.c.i)]
        @test maximum(abs, sum(i)) < 1e-6
        p_dc = 400 * average(y.at(y.m.bridge.dc_p.i))
        p_shaft = y.mean * 3000 * 2pi / 60
        p_copper = 0.05 * average(sum(abs2.(k) for k in i))
        @test p_dc ≈ p_shaft + p_copper + average(y.at(y.m.bridge.P_cond)) rtol = 0.002
        # Conduction loss by hand: 1.5*R_on*i^2, plus a little for the diodes in the dead time
        by_hand = 1.5 * 20e-3 * average(y.at(y.m.motor.i_d) .^ 2 .+ y.at(y.m.motor.i_q) .^ 2)
        @test by_hand < average(y.at(y.m.bridge.P_cond)) < by_hand + 6
        # Switching loss by hand: mean of |i| over a sine in three phases is 6/pi times its peak
        @test average(y.at(y.m.bridge.P_sw)) ≈ 6 / pi * 10e3 * 30e-6 * 65.8 rtol = 0.01
        after = range(4.5e-3, 0.025; length = 20_001)
        @test maximum(hypot.(s(after, idxs = y.m.motor.i_d).u, s(after, idxs = y.m.motor.i_q).u)) < 90
    end
end

if GROUP in ("All", "Frequency")
    @testset "Only 16 kHz meets the ripple limit and the loss budget" begin
        for f_sw in (12e3, 16e3, 20e3)
            s = steady(IMD.SwitchingTransient(; f_sw).sol)
            @test (s.ripple / s.mean <= 0.10) == (f_sw >= 16e3)
            @test (average(s.at(s.m.bridge.P_loss)) <= 200) == (f_sw <= 16e3)
            @test s.ripple ≈ REFERENCE_RIPPLE[f_sw] rtol = 0.03
            @test gate_edges(s) == 12 * round(Int, 0.005 * f_sw)
        end
    end
end

if GROUP in ("All", "Settings")
    @testset "The ripple doesn't depend on the solver settings" begin
        for f_sw in (10e3, 16e3)
            loose = steady(IMD.SwitchingTransient(; f_sw).sol)
            tight = steady(IMD.SwitchingTransient(; f_sw, abstol = 1e-8, reltol = 1e-8, dtmax = 1e-6).sol)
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
