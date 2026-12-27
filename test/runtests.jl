using InverterMotorDrive
using Test

const IMD = InverterMotorDrive

# TEST_GROUP selects "Swap", "Devices", "Settings", "Loop", "Buck", "DeadTime", "Surrogate" or "NewProfile"; the default runs all of them.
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
            tight = steady(analysis(; f_sw, abstol = 1e-8, reltol = 1e-8, dtmax = 2e-7).sol)
            @test loose.ripple ≈ tight.ripple rtol = 0.005
            @test loose.mean ≈ tight.mean rtol = 0.0005
            @test average(loose.at(loose.m.bridge.P_loss)) ≈ average(tight.at(tight.m.bridge.P_loss)) rtol = 0.0005
            @test gate_edges(loose) == gate_edges(tight)
        end
    end
    @testset "The solver steps over no pulse at low speed" begin
        # Without its step limit, the current in this run is wrong by up to 7 A
        levels, w_start, w_end = [0.0, 6, -26, 30, -36, 6, -26, 30], 90.0, 20.0
        currents(; limits...) = begin
            sol = IMD.ProfileTransient(; levels, w_start, w_end, limits...).sol
            sol(range(0, 0.04; length = 20_001), idxs = sol.prob.f.sys.motor.i_q).u
        end
        @test maximum(abs, currents() .- currents(; dtmax = 2e-7)) < 0.05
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

if GROUP in ("All", "Buck")
    include(joinpath(pkgdir(IMD), "scripts", "buck_metrics.jl"))
    @testset "The MOSFET against its datasheet" begin
        r = recovery(IMD.RecoveryTransient().sol)
        @test 1e9r.charge ≈ 196 rtol = 0.10
        @test 1e9r.time ≈ 23.1 rtol = 0.10
        g = gate_charge(IMD.GateChargeTransient().sol)
        @test 1e9g.total ≈ 40 rtol = 0.10
        @test g.plateau ≈ 5.0 rtol = 0.10
        @test 1e3g.on_resistance ≈ 3.8 rtol = 0.05
    end
    @testset "Buck converter from a cold start, with the default solver settings" begin
        sol = IMD.BuckTransient().sol
        @test string(sol.retcode) == "Success"
        r = buck(sol)
        @test r.step_error < 0.05
        @test r.final_error < 0.01
        @test r.highest_start < 12 * 1.01
        # Averaged model and hand formulas of scripts/buck_reference.py, which shares no code with Dyad
        @test 12 - r.lowest_mean ≈ 0.296 rtol = 0.10
        @test r.ripple ≈ 0.0341 rtol = 0.05
        for p in (r.light, r.full)
            @test p.balance < 1e-3
        end
        @test r.full.winding ≈ 0.508 rtol = 0.01
        # By hand at 10 A: conduction and dead time 1.02 W, output charge 61.4 nC * 48 V * 200 kHz = 0.59 W and
        # gate charge 0.17 W. Reverse recovery adds at most tau * 10 A * 48 V * 200 kHz = 1.06 W. A run with almost no
        # recovery loses 1.98 W, so the lower limit also fails without recovery
        @test 2.2 < r.full.loss < 1.05 * 2.84
        @test 0.95 < r.full.efficiency < 0.99
        tight = buck(IMD.BuckTransient(; abstol = 1e-8, reltol = 1e-8).sol)
        @test tight.lowest ≈ r.lowest atol = 1e-3
        @test tight.full.loss ≈ r.full.loss rtol = 0.005
    end
end

if GROUP in ("All", "Surrogate")
    include(joinpath(pkgdir(IMD), "scripts", "save_surrogate.jl"))
    @testset "The surrogate on profiles that the fit never used" begin
        profiles = surrogate_profiles("check")
        runs = compare.(profiles)
        errors = current_error.(runs)
        @test 100rms(reduce(vcat, errors)) < 2.0
        @test 100maximum(rms, errors) < 3.5
        # An untrained check: the block without its dynamics would follow the request at once
        lag = runs[1].request .- runs[1].full.torque
        @test rms(runs[1].block.torque .- runs[1].full.torque) < 0.3 * rms(lag)
        # The saved run of the switching drive is still what the model gives
        (; levels, w_start, w_end) = profiles[1]
        sol = IMD.ProfileTransient(; levels, w_start, w_end).sol
        t = range(0.02, 0.02 + 1 / 16e3; length = 2001)
        full = sol.prob.f.sys
        y = sol(t, idxs = full.motor.i_q).u
        @test (sum(y) - (y[1] + y[end]) / 2) / 2000 ≈ runs[1].full.i_q[321] atol = 0.02
        # Outputs of the block against the switching drive: loss, and phase currents averaged over each period
        @test sum(runs[1].block.loss) ≈ sum(runs[1].full.loss) rtol = 0.03
        block = IMD.SurrogateTransient(; levels, w_start, w_end).sol
        drive = block.prob.f.sys.drive
        middle = (100.5:639.5) ./ 16e3
        for (a, b) in ((drive.i_a, full.current_sensor.i_a), (drive.i_b, full.current_sensor.i_b), (drive.i_c, full.current_sensor.i_c))
            means = [sum(sol(range(x - 0.5 / 16e3, x + 0.5 / 16e3; length = 101)[1:end-1], idxs = b).u) / 100 for x in middle]
            @test rms(block(middle, idxs = a).u .- means) < 0.04 * 65.8
        end
    end
end

if GROUP in ("All", "DeadTime")
    @testset "Loss of the buck converter at six dead times" begin
        # Each run has its own process, because two models can't be built at the same time in one process
        function dead_time(n, limits = "")
            code = """
                using InverterMotorDrive
                include(joinpath(pkgdir(InverterMotorDrive), "scripts", "buck_metrics.jl"))
                r = buck(InverterMotorDrive.BuckTransient(; t_dead = $n * 1e-9, $limits).sol)
                println("result ", join((r.full.loss, r.full.diode, r.full.balance, r.step_error, r.final_error), " "))"""
            lines = readlines(`$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) -e $code`)
            loss, diode, balance, step_error, final_error = parse.(Float64, split(only(filter(startswith("result "), lines)))[2:end])
            return (; loss, diode, balance, step_error, final_error)
        end
        settings = [0, 5, 10, 20, 40, 100]
        jobs = [[(n, "") for n in settings]; (10, "abstol = 1e-7, reltol = 1e-7")]
        results = asyncmap(job -> dead_time(job...), jobs; ntasks = clamp(Sys.CPU_THREADS ÷ 2, 1, 7))
        runs, tight = Dict(zip(settings, results)), results[end]
        @test argmin(n -> runs[n].loss, settings) == 10
        @test runs[0].loss > 4 * runs[10].loss
        @test all(r -> r.step_error < 0.05 && r.final_error < 0.01 && r.balance < 1e-3, results)
        # Extra diode loss by hand: two dead times in each period, 10 A at 0.75 V
        @test runs[100].diode - runs[40].diode ≈ 2 * 0.75 * 10 * 60e-9 * 200e3 rtol = 0.05
        # Tighter tolerances give the same loss
        @test tight.loss ≈ runs[10].loss rtol = 0.01
    end
end

if GROUP in ("All", "NewProfile")
    include(joinpath(pkgdir(IMD), "scripts", "save_surrogate_profiles.jl"))
    @testset "Both models on a profile that is in neither the fit nor the check" begin
        c = new_profile()
        @test all(p -> p.levels != [0, 20, -10, 35, 5, -30, 15, 32], [surrogate_profiles("fit"); surrogate_profiles("check")])
        @test rms(current_error(c)) < 0.02
        @test sum(c.block.loss) ≈ sum(c.full.loss) rtol = 0.01
    end
end
