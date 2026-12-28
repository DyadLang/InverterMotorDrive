# Saves the curves for the surrogate deck in ../runs: the 8 check profiles, and one new
# profile that is in neither the fit nor the check. The new profile runs in the switching
# drive and in the surrogate.
#
#     julia +dyad-3.6.0 --project=. scripts/save_surrogate_profiles.jl
include("save_surrogate.jl")
metric(value, unit) = Dict("value" => value, "unit" => unit)

function save_run(id, component, metrics, header, columns)
    write(
        joinpath(RUNS, "$id.metrics.json"),
        JSON.json(
            Dict(
                "id" => id,
                "component" => "InverterMotorDriveDemo.Examples.$component",
                "inputs" => Dict(),
                "metrics" => metrics,
            ),
            1,
        ),
    )
    open(joinpath(RUNS, "$id.csv"), "w") do io
        println(io, header)
        foreach(row -> println(io, join(round.(row; sigdigits = 6), ",")), zip(columns...))
    end
    return println(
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

"""
    new_profile()

Run the new profile in both models.

It is the default profile of `ProfileDriveTransient` and `SurrogateBenchTransient`, from 50
to 300 rad/s.
"""
function new_profile()
    full, fast = IMD.ProfileDriveTransient().sol, IMD.SurrogateBenchTransient().sol
    string(full.retcode) == string(fast.retcode) == "Success" ||
        error("The new profile ended early")
    m, s = full.prob.f.sys, fast.prob.f.sys.drive
    t = range(0, 640 / 16.0e3; length = 640 * 200 + 1)
    function means(v)
        y = full(t, idxs = v).u
        # Trapezoidal mean of each switching period
        return map(0:639) do k
            x = @view y[(k * 200 + 1):((k + 1) * 200 + 1)]
            (sum(x) - (first(x) + last(x)) / 2) / 200
        end
    end
    middle = ((1:640) .- 0.5) ./ 16.0e3
    at(v) = fast(middle, idxs = v).u
    return (;
        t = middle, request = means(m.request.y),
        full = (;
            i_d = means(m.motor.i_d),
            i_q = means(m.motor.i_q),
            torque = means(m.motor.tau_em),
            loss = means(m.bridge.P_loss),
        ),
        block = (;
            i_d = at(s.hold_d.y),
            i_q = at(s.hold_q.y),
            torque = at(s.tau),
            loss = at(s.P_loss),
        ),
    )
end

if abspath(PROGRAM_FILE) == @__FILE__
    for (k, profile) in enumerate(surrogate_profiles("check"))
        c = compare(profile)
        save_run(
            "surrogate_check_$k", "SurrogateBench",
            Dict(
                "current_error_percent" => metric(100rms(current_error(c)), "%"),
                "torque_error" => metric(rms(c.block.torque .- c.full.torque), "N m"),
                "energy_error_percent" =>
                    metric(100abs(sum(c.block.loss) / sum(c.full.loss) - 1), "%"),
                "speed_start" => metric(profile.w_start * 30 / pi, "rpm"),
                "speed_end" => metric(profile.w_end * 30 / pi, "rpm")
            ),
            "t_ms,torque_request,torque_switching,torque_surrogate," *
                "loss_switching,loss_surrogate",
            (
                1.0e3 .* c.t,
                c.request,
                c.full.torque,
                c.block.torque,
                c.full.loss,
                c.block.loss,
            )
        )
    end

    c = new_profile()
    seconds(name, analysis; limits...) = solve_time(name, analysis; limits...)["solve_s"]
    save_run(
        "profile_switching", "ProfileDrive",
        Dict(
            "solve_time_ms" => metric(
                1.0e3 *
                    seconds("switching drive", IMD.ProfileDriveTransient; dtmax = 5.0e-7),
                "ms",
            ),
            "mean_loss" => metric(sum(c.full.loss) / 640, "W")
        ),
        "t_ms,torque_request,torque,loss",
        (1.0e3 .* c.t, c.request, c.full.torque, c.full.loss)
    )
    save_run(
        "profile_surrogate", "SurrogateBench",
        Dict(
            "solve_time_ms" =>
                metric(1.0e3 * seconds("surrogate", IMD.SurrogateBenchTransient), "ms"),
            "mean_loss" => metric(sum(c.block.loss) / 640, "W"),
            "current_error_percent" => metric(100rms(current_error(c)), "%"),
            "torque_error" => metric(rms(c.block.torque .- c.full.torque), "N m"),
            "energy_error_percent" =>
                metric(100abs(sum(c.block.loss) / sum(c.full.loss) - 1), "%")
        ),
        "t_ms,torque_request,torque,loss",
        (1.0e3 .* c.t, c.request, c.block.torque, c.block.loss)
    )
end
