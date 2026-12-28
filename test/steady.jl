# Steady values of a drive, used by several tests
average(x) = sum(x) / length(x)

"""
    steady(sol)

Read the steady torque and its ripple over the last electrical period.

That is 20 ms to 25 ms, on a grid that resolves the ripple.
"""
function steady(sol)
    m = sol.prob.f.sys
    t = range(0.02, 0.025; length = 50_001)[1:(end - 1)]
    at(v) = sol(t, idxs = v).u
    tau = at(m.motor.tau_em)
    return (; at, m, mean = average(tau), ripple = maximum(tau) - minimum(tau))
end

"""
    gate_edges(s)

Count the edges of all six gates in the last electrical period.
"""
gate_edges(s) = sum(
    count(!iszero, diff(s.at(g))) for
        leg in (s.m.bridge.leg_a, s.m.bridge.leg_b, s.m.bridge.leg_c) for
        g in (leg.g_up, leg.g_low)
)
