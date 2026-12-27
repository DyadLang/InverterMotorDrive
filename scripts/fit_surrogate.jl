# Fits the surrogate to the profiles in ../runs/surrogate with linear least squares, writes its data to
# ../dyad/surrogate_data.dyad and saves the error on the 8 profiles that the fit never uses.
#
#     julia +dyad-3.6.0 --project=. scripts/fit_surrogate.jl
using JSON, LinearAlgebra
const DIR = joinpath(@__DIR__, "..", "runs", "surrogate")
const COLUMNS = ("torque_request", "speed", "i_d_ref", "i_q_ref", "i_d", "i_q", "torque", "loss")
const T_SCALE, W_SCALE, I_DIR = 40.0, 314.16, 3.0
const I_RATED = 65.8   # Peak phase current at 32 N m

function profiles(kind)
    names = filter(f -> startswith(f, kind) && endswith(f, ".csv"), sort(readdir(DIR)))
    map(names) do f
        rows = [parse.(Float64, split(l, ",")) for l in readlines(joinpath(DIR, f))[2:end]]
        NamedTuple{Symbol.(COLUMNS)}(Tuple(getindex.(rows, i) for i in eachindex(COLUMNS)))
    end
end
stack_rows(f, data) = reduce(vcat, f.(data))
rms(x) = sqrt(sum(abs2, x) / length(x))

powers(d) = reduce(hcat, [(d.torque_request ./ T_SCALE) .^ k for k in 1:7])
torque_terms(i_d, i_q) = [i_q i_d .* i_q]
function loss_terms(i_d, i_q, w)
    i = hypot.(i_d, i_q)
    return [i i .^ 2 i .* w ./ W_SCALE i .^ 2 .* w ./ W_SCALE]
end
"The 12 terms of one period: two past currents, two past references, the integral of the error and the direction."
function terms(y1, y2, r1, r2, z)
    a = sqrt(y1[1]^2 + y1[2]^2 + I_DIR^2)
    return [y1; y2; r1; r2; z; y1 ./ a]
end

data = profiles("fit")
MAP = stack_rows(powers, data) \ stack_rows(d -> [d.i_d_ref d.i_q_ref], data)
X, Y = Vector{Float64}[], Vector{Float64}[]
for d in data
    r, y = powers(d) * MAP, [d.i_d d.i_q]
    z = [zeros(1, 2); cumsum(r .- y; dims = 1)]
    for k in 3:size(y, 1)
        push!(X, terms(y[k-1, :], y[k-2, :], r[k-1, :], r[k-2, :], z[k, :]))
        push!(Y, y[k, :])
    end
end
STEP = stack(X)' \ stack(Y)'
TORQUE = stack_rows(d -> torque_terms(d.i_d, d.i_q), data) \ stack_rows(d -> d.torque, data)
LOSS = stack_rows(d -> loss_terms(d.i_d, d.i_q, d.speed), data) \ stack_rows(d -> d.loss, data)

"Runs the surrogate on its own output, from the torque request and the speed only."
function simulate(d)
    r = powers(d) * MAP
    y, z = zeros(size(r)), zeros(2)
    for k in 3:size(y, 1)
        z .+= r[k-1, :] .- y[k-1, :]
        y[k, :] = STEP' * terms(y[k-1, :], y[k-2, :], r[k-1, :], r[k-2, :], z)
    end
    return y, torque_terms(y[:, 1], y[:, 2]) * TORQUE, loss_terms(y[:, 1], y[:, 2], d.speed) * LOSS
end
function report(data)
    runs = map(data) do d
        y, torque, loss = simulate(d)
        (; current = y .- [d.i_d d.i_q], torque = torque .- d.torque, loss = loss .- d.loss, mean_loss = abs(sum(loss) / sum(d.loss) - 1))
    end
    all(f) = reduce(vcat, getproperty.(runs, f))
    return Dict("current_error_percent" => 100rms(all(:current)) / I_RATED, "worst_profile_percent" => 100maximum(r -> rms(r.current), runs) / I_RATED,
        "peak_error_percent" => 100maximum(abs, all(:current)) / I_RATED, "torque_error" => rms(all(:torque)), "loss_error" => rms(all(:loss)),
        "energy_error_percent" => 100maximum(r -> r.mean_loss, runs))
end
units = Dict("torque_error" => "N m", "loss_error" => "W")
for (id, kind) in (("surrogate_fit", "fit"), ("surrogate_check", "check"))
    e = report(profiles(kind))
    write(joinpath(@__DIR__, "..", "runs", "$id.metrics.json"), JSON.json(Dict("id" => id, "component" => "InverterMotorDrive.DriveSurrogate",
        "inputs" => Dict(), "metrics" => Dict(k => Dict("value" => v, "unit" => get(units, k, "%")) for (k, v) in e)), 1))
    println(id, ": ", e)
end

list(x) = "[" * join(x, ", ") * "]"
write(joinpath(@__DIR__, "..", "dyad", "surrogate_data.dyad"), """
# Written by scripts/fit_surrogate.jl. Don't edit it by hand.

"Fitted coefficients of `DriveSurrogate`."
partial component DriveSurrogateData
  "Direct-axis reference current as a polynomial in the torque request over 40 N m"
  parameter map_d::Real[7] = $(list(MAP[:, 1]))
  "Quadrature-axis reference current as a polynomial in the torque request over 40 N m"
  parameter map_q::Real[7] = $(list(MAP[:, 2]))
  "Step coefficients of the direct-axis current"
  parameter step_d::Real[12] = $(list(STEP[:, 1]))
  "Step coefficients of the quadrature-axis current"
  parameter step_q::Real[12] = $(list(STEP[:, 2]))
  "Torque per ampere, and torque per product of both currents"
  parameter k_torque::Real[2] = $(list(TORQUE))
  "Loss coefficients: current, its square, and both times the speed over 314.16 rad/s"
  parameter k_loss::Real[4] = $(list(LOSS))
end
""")
