using Random
"Torque levels, start speed and end speed of the random profiles: 24 for the fit, 8 for the check."
function surrogate_profiles(kind)
    rng, count = kind == "fit" ? (Xoshiro(1), 24) : (Xoshiro(2), 8)
    return map(1:count) do k
        levels = 40 .* (2 .* rand(rng, 8) .- 1)
        levels[1] = 0
        w = 314.16 .* rand(rng, 2)
        (; name = "$(kind)_$(lpad(k, 2, '0'))", levels, w_start = w[1], w_end = w[2])
    end
end
