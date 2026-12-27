# Runs the switching drive on random torque and speed profiles and saves the mean of every switching period.
# The profiles are split over processes: part 0, 1, 2 and 3 can run at the same time.
#
#     julia +dyad-3.6.0 --project=. scripts/surrogate_data.jl fit 0
#     julia +dyad-3.6.0 --project=. scripts/surrogate_data.jl check 0
#
# `fit` makes the 24 profiles for the fit, `check` makes the 8 profiles that the fit never uses.
using InverterMotorDrive
include("surrogate_profiles.jl")
const IMD = InverterMotorDrive
const PERIODS, POINTS = 640, 200

function save_profile((; name, levels, w_start, w_end))
    sol = IMD.ProfileTransient(; levels, w_start, w_end).sol
    string(sol.retcode) == "Success" || error("$name: $(sol.retcode)")
    m = sol.prob.f.sys
    t = range(0, PERIODS / 16e3; length = PERIODS * POINTS + 1)
    function means(v)
        y = sol(t, idxs = v).u
        return [(sum(@view y[k*POINTS+1:(k+1)*POINTS+1]) - (y[k*POINTS+1] + y[(k+1)*POINTS+1]) / 2) / POINTS for k in 0:PERIODS-1]
    end
    columns = means.((m.request.y, m.motor.w, m.reference.i_d_ref, m.reference.i_q_ref, m.motor.i_d, m.motor.i_q, m.motor.tau_em, m.bridge.P_loss))
    open(joinpath(@__DIR__, "..", "runs", "surrogate", "$name.csv"), "w") do io
        println(io, "torque_request,speed,i_d_ref,i_q_ref,i_d,i_q,torque,loss")
        foreach(row -> println(io, join(round.(row; sigdigits = 6), ",")), zip(columns...))
    end
end

kind, part = ARGS[1], parse(Int, ARGS[2])
mkpath(joinpath(@__DIR__, "..", "runs", "surrogate"))
foreach(save_profile, surrogate_profiles(kind)[part+1:4:end])
