# Runs the buck converter and its two device tests, and saves curves and metrics in ../runs.
#
#     julia +dyad-3.6.0 --project=. scripts/save_buck.jl
using InverterMotorDriveDemo, JSON
include("buck_metrics.jl")
const RUNS = joinpath(@__DIR__, "..", "runs")
metric(value, unit) = Dict("value" => value, "unit" => unit)

function save(id, component, metrics, header, columns)
    open(joinpath(RUNS, "$id.metrics.json"), "w") do io
        JSON.print(
            io,
            Dict(
                "id" => id,
                "component" => "InverterMotorDriveDemo.Examples.$component",
                "inputs" => Dict(),
                "metrics" => metrics,
            ),
            1,
        )
    end
    open(joinpath(RUNS, "$id.csv"), "w") do io
        println(io, join(header, ","))
        foreach(row -> println(io, join(round.(row; sigdigits = 7), ",")), zip(columns...))
    end
    return foreach(
        k -> println(id, ": ", k, " = ", metrics[k]["value"], " ", metrics[k]["unit"]),
        sort(collect(keys(metrics))),
    )
end

let sol = InverterMotorDriveDemo.Examples.RecoveryBenchTransient().sol
    r = recovery(sol)
    t = range(0, 100.0e-9; step = 0.1e-9)
    save(
        "recovery", "RecoveryBench",
        Dict(
            "charge" => metric(1.0e9r.charge, "nC"),
            "time" => metric(1.0e9r.time, "ns"),
            "peak_current" => metric(r.peak, "A"),
        ),
        ["t_ns", "diode_current"], [1.0e9 .* t, -sol(t, idxs = sol.prob.f.sys.device.d.i).u]
    )
end
let sol = InverterMotorDriveDemo.Examples.GateChargeBenchTransient().sol
    r = gate_charge(sol)
    t = range(0, 500.0e-9; step = 0.5e-9)
    m = sol.prob.f.sys
    save(
        "gate_charge", "GateChargeBench",
        Dict(
            "total" => metric(1.0e9r.total, "nC"),
            "plateau" => metric(r.plateau, "V"),
            "on_resistance" => metric(1.0e3r.on_resistance, "mΩ"),
        ),
        ["charge_nC", "gate_voltage", "drain_voltage"],
        [1.0e8 .* t, sol(t, idxs = m.device.g.v).u, sol(t, idxs = m.device.d.v).u]
    )
end

wait_time = @elapsed InverterMotorDriveDemo.Examples.SynchronousBuckTransient()
repeat_time = @elapsed sol = InverterMotorDriveDemo.Examples.SynchronousBuckTransient().sol
r = buck(sol)
m = sol.prob.f.sys
metrics = Dict(
    "lowest_after_step" => metric(r.lowest, "V"),
    "highest_after_step" => metric(r.highest, "V"),
    "lowest_mean_after_step" => metric(r.lowest_mean, "V"),
    "largest_step_error_percent" => metric(100r.step_error, "%"),
    "highest_at_start" => metric(r.highest_start, "V"),
    "final_error_percent" => metric(100r.final_error, "%"),
    "output_ripple" => metric(1.0e3r.ripple, "mV"),
    "peak_inductor_current" => metric(r.peak_inductor, "A"),
    "input_5A" => metric(r.light.input, "W"), "loss_5A" => metric(r.light.loss, "W"),
    "efficiency_5A" => metric(100r.light.efficiency, "%"),
    "input_10A" => metric(r.full.input, "W"), "loss_10A" => metric(r.full.loss, "W"),
    "efficiency_10A" => metric(100r.full.efficiency, "%"),
    "high_side_loss_10A" => metric(r.full.high, "W"),
    "low_side_loss_10A" => metric(r.full.low, "W"),
    "winding_loss_10A" => metric(r.full.winding, "W"),
    "channel_heat_10A" => metric(r.full.channel, "W"),
    "diode_heat_10A" => metric(r.full.diode, "W"),
    "drive_power_10A" => metric(r.full.drive, "W"),
    "energy_difference_percent" => metric(100r.full.balance, "%"),
    "solver_steps" => metric(sol.stats.naccept, "-"),
    "wait_time_s" => metric(wait_time, "s"), "repeat_time_s" =>
        metric(repeat_time, "s")
)
curve(t, scale) = [
    scale .* t,
    (
        sol(t, idxs = v).u for
            v in (m.filter.v_out, m.filter.inductor.i, m.controller.duty)
    )...,
]
save(
    "buck",
    "SynchronousBuck",
    metrics,
    ["t_ms", "v_out", "inductor_current", "duty"],
    curve(range(0, 2.0e-3; step = 1.0e-6), 1.0e3),
)
# One turn-on and turn-off of the upper switch at 10 A
t = range(1.9875e-3, 1.9925e-3; step = 1.0e-9)
open(joinpath(RUNS, "buck_edges.csv"), "w") do io
    println(io, "t_us,switch_node,gate_high,gate_low,current_high")
    columns = (
        1.0e6 .* (t .- t[1]),
        (sol(t, idxs = v).u for v in (m.high.s.v, m.high.v_gs, m.low.v_gs, m.high.d.i))...,
    )
    foreach(row -> println(io, join(round.(row; sigdigits = 6), ",")), zip(columns...))
end
