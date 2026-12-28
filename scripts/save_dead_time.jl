# Runs the buck converter with different dead times, and saves one turn-on of the upper
# switch at 10 A and the loss of each run in ../runs.
#
#     julia +dyad-3.6.0 --project=. scripts/save_dead_time.jl 0 5 10 20 40 100
#
# The dead times are in ns.
using InverterMotorDriveDemo, JSON
const IMD = InverterMotorDriveDemo.Examples
include("buck_metrics.jl")
const RUNS = joinpath(@__DIR__, "..", "runs")
metric(value, unit) = Dict("value" => value, "unit" => unit)

for t_dead in parse.(Int, ARGS)
    sol = IMD.SynchronousBuckTransient(; t_dead = t_dead * 1.0e-9).sol
    r, m = buck(sol), sol.prob.f.sys
    # One turn-on of the upper switch near the end. Time zero is the moment when the lower
    # gate falls through 5 V. The gate voltage also dips while it rises, so the gate must be
    # at 10 V before and at 0 V after that moment
    period = range(1.989e-3, 1.996e-3; step = 1.0e-10)
    gate = sol(period, idxs = m.low.v_gs).u
    zero = period[
        findfirst(
            k -> gate[k] >= 5 > gate[k + 1]&&gate[k - 500] > 9&&gate[k + 2000] < 1,
            501:(length(gate) - 2000),
        ) + 500,
    ]
    t = range(-50.0e-9, 200.0e-9; step = 0.25e-9)
    at(v) = sol(zero .+ t, idxs = v).u
    gate_high, gate_low, current, node =
        at(m.high.v_gs), at(m.low.v_gs), at(m.high.d.i), at(m.high.s.v)
    id = "buck_dead_$(t_dead)ns"
    metrics =
        Dict(
        "loss_10A" => metric(r.full.loss, "W"), "loss_5A" => metric(r.light.loss, "W"),
        "efficiency_10A" => metric(100r.full.efficiency, "%"),
        "channel_heat_10A" => metric(r.full.channel, "W"),
        "diode_heat_10A" => metric(r.full.diode, "W"),
        "largest_step_error_percent" => metric(100r.step_error, "%"),
        "final_error_percent" => metric(100r.final_error, "%"),
        "peak_current_high" => metric(maximum(current), "A"),
        "energy_difference_percent" => metric(100r.full.balance, "%")
    )
    write(
        joinpath(RUNS, "$id.metrics.json"),
        JSON.json(
            Dict(
                "id" => id, "component" => "InverterMotorDriveDemo.Examples.SynchronousBuck",
                "inputs" => Dict("t_dead" => t_dead * 1.0e-9), "metrics" => metrics
            ), 1
        ),
    )
    open(joinpath(RUNS, "$id.csv"), "w") do io
        println(io, "t_ns,switch_node,gate_high,gate_low,current_high")
        foreach(
            row -> println(io, join(round.(row; sigdigits = 6), ",")),
            zip(1.0e9 .* t, node, gate_high, gate_low, current),
        )
    end
    println(
        id,
        ": ",
        join(
            (
                "$k = $(round(metrics[k]["value"]; digits = 3))" for
                    k in sort(collect(keys(metrics)))
            ),
            ", ",
        ),
    )
end
