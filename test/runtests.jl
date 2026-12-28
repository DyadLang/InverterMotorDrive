# `GROUP` selects one group: Generated, Swap, Devices, Settings, Loop, Buck, DeadTime,
# Surrogate or NewProfile. `All` runs every group.
const GROUP = get(ENV, "GROUP", "All")

if GROUP in ("All", "Generated")
    include("test_generated.jl")
end
if GROUP in ("All", "Swap")
    include("test_swap.jl")
end
if GROUP in ("All", "Devices")
    include("test_devices.jl")
end
if GROUP in ("All", "Settings")
    include("test_settings.jl")
end
if GROUP in ("All", "Loop")
    include("test_loop.jl")
end
if GROUP in ("All", "Buck")
    include("test_buck.jl")
end
if GROUP in ("All", "DeadTime")
    include("test_dead_time.jl")
end
if GROUP in ("All", "Surrogate")
    include("test_surrogate.jl")
end
if GROUP in ("All", "NewProfile")
    include("test_new_profile.jl")
end
