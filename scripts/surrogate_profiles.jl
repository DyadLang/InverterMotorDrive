using JSON
"""
    surrogate_profiles(kind)

Read the torque levels, start speed and end speed of the profiles.

`"fit"` gives the 24 random ones for the fit, and `"check"` 8 other random ones.
"""
function surrogate_profiles(kind)
    all = JSON.parsefile(joinpath(@__DIR__, "..", "runs", "surrogate", "profiles.json"))
    return [
        (;
            name = p["name"],
            levels = Float64.(p["levels"]),
            w_start = p["w_start"],
            w_end = p["w_end"],
        ) for p in all if startswith(p["name"], kind)
    ]
end
