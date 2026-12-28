# Compares the block `DriveSurrogate` with the saved runs of the switching drive on the 8
# profiles that the fit never used, times both, and saves the results in ../runs.
#
#     julia +dyad-3.6.0 --project=. scripts/save_surrogate.jl
using InverterMotorDriveDemo, JSON
include("surrogate_profiles.jl")
include("solve_time.jl")
const IMD = InverterMotorDriveDemo.Examples
const RUNS = joinpath(@__DIR__, "..", "runs")
rms(x) = sqrt(sum(abs2, x) / length(x))

"""
    compare(profile)

Return the mean currents, torque and loss of each period from both models.

The switching drive comes from its saved run, and the surrogate block runs here.
"""
function compare((; name, levels, w_start, w_end))
    lines = readlines(joinpath(RUNS, "surrogate", "$name.csv"))
    header = split(lines[1], ",")
    rows = [parse.(Float64, split(l, ",")) for l in lines[2:end]]
    saved(c) = getindex.(rows, findfirst(==(c), header))
    sol = IMD.SurrogateBenchTransient(; levels, w_start, w_end).sol
    string(sol.retcode) == "Success" || error("$name: $(sol.retcode)")
    m = sol.prob.f.sys.drive
    # The block holds its outputs for a period, so the value in the middle is the mean
    t = ((1:length(rows)) .- 0.5) ./ 16.0e3
    at(v) = sol(t, idxs = v).u
    return (;
        t, request = saved("torque_request"),
        full = (;
            i_d = saved("i_d"),
            i_q = saved("i_q"),
            torque = saved("torque"),
            loss = saved("loss"),
        ),
        block = (;
            i_d = at(m.hold_d.y),
            i_q = at(m.hold_q.y),
            torque = at(m.tau),
            loss = at(m.P_loss),
        ),
    )
end
"""
    current_error(c)

Compute the length of the current error, over the peak phase current at 32 N m.

Its RMS value equals the RMS error of a phase current over the RMS value of that current.
"""
current_error(c) = hypot.(c.block.i_d .- c.full.i_d, c.block.i_q .- c.full.i_q) ./ 65.8

if abspath(PROGRAM_FILE) == @__FILE__
    metric(value, unit) = Dict("value" => value, "unit" => unit)
    runs = compare.(surrogate_profiles("check"))
    errors = current_error.(runs)
    energy(c) = abs(sum(c.block.loss) / sum(c.full.loss) - 1)
    fast = solve_time("surrogate", IMD.SurrogateBenchTransient)
    full = solve_time("switching drive", IMD.ProfileDriveTransient; dtmax = 5.0e-7)
    averaged = solve_time("averaged drive", () -> IMD.MotorDriveTransient(; f_sw = 16.0e3))
    per_ms(x) = 1.0e3 * x["solve_s"] / x["simulated_ms"]
    metrics = Dict(
        "current_error_percent" => metric(100rms(reduce(vcat, errors)), "%"),
        "worst_profile_percent" => metric(100maximum(rms, errors), "%"),
        "peak_error_percent" => metric(100maximum(e -> maximum(abs, e), errors), "%"),
        "peak_after_start_percent" =>
            metric(100maximum(c -> maximum(abs, current_error(c)[81:end]), runs), "%"),
        "torque_error" => metric(
            rms(reduce(vcat, [c.block.torque .- c.full.torque for c in runs])),
            "N m",
        ),
        "energy_error_percent" => metric(100maximum(energy, runs), "%"),
        "solve_ms_per_ms" => metric(per_ms(fast), "ms"),
        "switching_solve_ms_per_ms" => metric(per_ms(full), "ms"),
        "averaged_solve_ms_per_ms" => metric(per_ms(averaged), "ms"),
        "speedup" => metric(per_ms(full) / per_ms(fast), "-"),
        "speedup_averaged" => metric(per_ms(averaged) / per_ms(fast), "-")
    )
    write(
        joinpath(RUNS, "surrogate.metrics.json"),
        JSON.json(
            Dict(
                "id" => "surrogate",
                "component" => "InverterMotorDriveDemo.Surrogate.DriveSurrogate",
                "inputs" => Dict(),
                "metrics" => metrics,
            ),
            1,
        ),
    )
    foreach(
        k -> println("surrogate: ", k, " = ", metrics[k]["value"]),
        sort(collect(keys(metrics))),
    )
    println("profiles: ", round.(100 .* rms.(errors); digits = 2))
    c = runs[1]
    open(joinpath(RUNS, "surrogate.csv"), "w") do io
        println(
            io,
            "t_ms,torque_request,torque_switching,torque_surrogate," *
                "loss_switching,loss_surrogate",
        )
        foreach(
            row -> println(io, join(round.(row; sigdigits = 6), ",")),
            zip(
                1.0e3 .* c.t,
                c.request,
                c.full.torque,
                c.block.torque,
                c.full.loss,
                c.block.loss,
            ),
        )
    end
end
