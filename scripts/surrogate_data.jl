# Runs the switching drive on the profiles in ../runs/surrogate/profiles.json and saves the
# mean of every switching period. All 32 runs take about ten minutes in one process:
#
#     julia +dyad-3.6.0 --project=. scripts/surrogate_data.jl
#
# To split them over four processes, add a part from 0 to 3.
using InverterMotorDriveDemo
include("surrogate_profiles.jl")
const IMD = InverterMotorDriveDemo.Examples
const PERIODS, POINTS = 640, 200

function save_profile((; name, levels, w_start, w_end))
    sol = IMD.ProfileDriveTransient(; levels, w_start, w_end).sol
    string(sol.retcode) == "Success" || error("$name: $(sol.retcode)")
    m = sol.prob.f.sys
    t = range(0, PERIODS / 16.0e3; length = PERIODS * POINTS + 1)
    function means(v)
        y = sol(t, idxs = v).u
        return [
            (
                sum(@view y[(k * POINTS + 1):((k + 1) * POINTS + 1)]) -
                    (y[k * POINTS + 1] + y[(k + 1) * POINTS + 1]) / 2
            ) / POINTS for k in 0:(PERIODS - 1)
        ]
    end
    columns = means.(
        (
            m.request.y,
            m.motor.w,
            m.reference.i_d_ref,
            m.reference.i_q_ref,
            m.motor.i_d,
            m.motor.i_q,
            m.motor.tau_em,
            m.bridge.P_loss,
        )
    )
    return open(joinpath(@__DIR__, "..", "runs", "surrogate", "$name.csv"), "w") do io
        println(io, "torque_request,speed,i_d_ref,i_q_ref,i_d,i_q,torque,loss")
        foreach(row -> println(io, join(round.(row; sigdigits = 6), ",")), zip(columns...))
    end
end

runs = [surrogate_profiles("fit"); surrogate_profiles("check")]
foreach(save_profile, isempty(ARGS) ? runs : runs[(parse(Int, ARGS[1]) + 1):4:end])
