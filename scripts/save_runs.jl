# Runs one case and saves its curves and metrics in ../runs. Cases are independent, so they
# can run at the same time:
#
#     julia +dyad-3.6.0 --project=. scripts/save_runs.jl sic_10k
#
# Cases: averaged_10k, sic_10k, sic_12k, sic_16k, sic_20k, igbt_10k, igbt_12k, igbt_16k,
# igbt_20k, loop_10k, margins
using InverterMotorDriveDemo, JSON
const IMD = InverterMotorDriveDemo.Examples
include("margins.jl")
const RUNS = joinpath(@__DIR__, "..", "runs")

metric(value, unit) = Dict("value" => value, "unit" => unit)

function write_csv(id, header, columns)
    return open(joinpath(RUNS, "$id.csv"), "w") do io
        println(io, join(header, ","))
        foreach(row -> println(io, join(round.(row; sigdigits = 7), ",")), zip(columns...))
    end
end

function save(id, component, inputs, metrics, header = String[], columns = [])
    open(joinpath(RUNS, "$id.metrics.json"), "w") do io
        JSON.print(
            io,
            Dict(
                "id" => id,
                "component" => component,
                "inputs" => inputs,
                "metrics" => metrics,
            ),
            1,
        )
    end
    isempty(columns) || write_csv(id, header, columns)
    return foreach(
        k -> println(id, ": ", k, " = ", metrics[k]["value"], " ", metrics[k]["unit"]),
        sort(collect(keys(metrics))),
    )
end

average(x) = sum(x) / length(x)

"""
    torque_step(id, analysis, component, f_sw)

Run the torque step with one of the bridges and save it.

The wait is the first run of the switching drive after an averaged run in the same session.
Both are already compiled by Dyad. `live_change.jl` times the whole change, from the edited
line to the result.
"""
function torque_step(id, analysis, component, f_sw)
    !startswith(id, "averaged") && IMD.MotorDriveTransient()
    wait_time = @elapsed analysis(; f_sw)
    repeat_time = @elapsed r = analysis(; f_sw)
    sol = r.sol
    m = sol.prob.f.sys
    # Steady values come from the last electrical period, on a grid that also resolves the
    # ripple
    t = range(0.02, 0.025; length = 50_001)[1:(end - 1)]
    at(v) = sol(t, idxs = v).u
    tau = at(m.motor.tau_em)
    after = range(4.5e-3, 0.025; length = 100_001)
    amplitude = hypot.(sol(after, idxs = m.motor.i_d).u, sol(after, idxs = m.motor.i_q).u)
    metrics = Dict(
        "mean_torque" => metric(average(tau), "N m"),
        "torque_ripple" => metric(maximum(tau) - minimum(tau), "N m"),
        "torque_ripple_percent" =>
            metric(100 * (maximum(tau) - minimum(tau)) / average(tau), "%"),
        "peak_current" => metric(maximum(amplitude), "A"),
        "conduction_loss" => metric(average(at(m.bridge.P_cond)), "W"),
        "switching_loss" => metric(average(at(m.bridge.P_sw)), "W"),
        "inverter_loss" => metric(average(at(m.bridge.P_loss)), "W"),
        "solver_steps" => metric(sol.stats.naccept, "-"),
        "wait_time_s" => metric(wait_time, "s"),
        "repeat_time_s" => metric(repeat_time, "s")
    )
    if !startswith(id, "averaged")
        edges = sum(
            count(!iszero, diff(at(g))) for
                leg in (m.bridge.leg_a, m.bridge.leg_b, m.bridge.leg_c) for
                g in (leg.g_up, leg.g_low)
        )
        metrics["gate_edges"] = metric(edges, "-")
        metrics["gate_edges_expected"] = metric(12 * round(Int, 0.005 * f_sw), "-")
    end
    # <id>.csv shows the torque step. <id>_steady.csv holds the last period, which the
    # metrics use
    names = [
        "t_ms",
        "torque",
        "i_a",
        "i_b",
        "i_c",
        "i_d",
        "i_q",
        "duty_a",
        "v_a",
        "inverter_loss",
    ]
    curves = [
        m.motor.tau_em,
        m.motor.a.i,
        m.motor.b.i,
        m.motor.c.i,
        m.motor.i_d,
        m.motor.i_q,
        m.controller.duty_a,
        m.bridge.a.v,
        m.bridge.P_loss,
    ]
    table(grid) = [1.0e3 .* grid, (sol(grid, idxs = v).u for v in curves)...]
    write_csv("$(id)_steady", names, table(range(0.02, 0.025; step = 1.0e-6)))
    return save(
        id,
        "InverterMotorDriveDemo.Examples.$component",
        Dict("f_sw" => f_sw),
        metrics,
        names,
        table(range(4.5e-3, 9.5e-3; step = 2.0e-6)),
    )
end

function run_case(id)
    return if id == "margins"
        metrics = Dict{String, Any}()
        for f in (10.0e3, 12.0e3, 16.0e3, 20.0e3)
            k = "$(round(Int, f / 1.0e3))k"
            q, d = classical_margins(IMD.CurrentLoopQAxisMargins(f_sw = f).S),
                classical_margins(IMD.CurrentLoopDAxisMargins(f_sw = f).S)
            metrics["phase_margin_$k"] = metric(min(q[1], d[1]), "deg")
            metrics["gain_margin_$k"] = metric(min(q[2], d[2]), "dB")
        end
        save(
            id,
            "InverterMotorDriveDemo.Examples.CurrentLoop",
            Dict("f_sw" => [10.0e3, 12.0e3, 16.0e3, 20.0e3]),
            metrics,
        )
    elseif id == "loop_10k"
        a, c = IMD.MotorDriveTransient().sol, IMD.CurrentLoopTransient().sol
        t = range(4.5e-3, 0.025; step = 5.0e-6)
        x, y = a(t, idxs = a.prob.f.sys.motor.i_q).u, c(t, idxs = c.prob.f.sys.motor.i_q).u
        save(
            id, "InverterMotorDriveDemo.Examples.CurrentLoop", Dict("f_sw" => 10.0e3),
            Dict(
                "step_rms_difference" =>
                    metric(sqrt(average(abs2.(x .- y)[t .<= 0.01])), "A"),
                "peak_i_q_sampled" => metric(maximum(x), "A"),
                "peak_i_q_continuous" => metric(maximum(y), "A"),
                "final_difference" => metric(abs(x[end] - y[end]), "A")
            ),
            ["t_ms", "i_q_sampled", "i_q_continuous"], [1.0e3 .* t, x, y]
        )
    else
        kind, f = split(id, "_")
        f_sw = 1.0e3 * parse(Float64, chop(f))
        analysis, component = Dict(
            "averaged" => (IMD.MotorDriveTransient, "MotorDrive"),
            "sic" => (IMD.SwitchingMotorDriveTransient, "SwitchingMotorDrive"),
            "igbt" => (IMD.IGBTMotorDriveTransient, "IGBTMotorDrive")
        )[kind]
        torque_step(id, analysis, component, f_sw)
    end
end

foreach(run_case, ARGS)
