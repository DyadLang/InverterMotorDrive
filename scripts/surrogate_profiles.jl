using JSON
"Torque levels, start speed and end speed of the profiles: 24 random ones for the fit, 8 other random ones for the check."
function surrogate_profiles(kind)
    all = JSON.parsefile(joinpath(@__DIR__, "..", "runs", "surrogate", "profiles.json"))
    return [(; name = p["name"], levels = Float64.(p["levels"]), w_start = p["w_start"], w_end = p["w_end"]) for p in all if startswith(p["name"], kind)]
end
