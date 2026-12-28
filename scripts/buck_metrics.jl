# Results of the buck converter and its device tests. The tests and save_buck.jl both use
# them.
integral(t, y) = step(t) * (sum(y) - (first(y) + last(y)) / 2)

"""
    recovery(sol)

Compute the reverse recovery as the datasheet defines it.

It lasts from the zero crossing until the current is back at 25 % of its peak.
"""
function recovery(sol)
    t = range(0, 100.0e-9; length = 200_001)
    i = -sol(t, idxs = sol.prob.f.sys.device.d.i).u
    start, (peak, at) = findfirst(<(0), i), findmin(i)
    stop = at - 1 + findfirst(>(0.25peak), i[at:end])
    return (;
        charge = -integral(t[start:stop], i[start:stop]),
        time = t[stop] - t[start],
        peak = -peak,
    )
end

"""
    gate_charge(sol)

Compute the charge that brings the gate to 10 V, and the plateau voltage.

The plateau is the gate voltage when the load current reaches 95 % of 46 A.
"""
function gate_charge(sol)
    m = sol.prob.f.sys
    t = range(0, 500.0e-9; length = 50_001)
    v, d = sol(t, idxs = m.device.g.v).u, sol(t, idxs = m.device.d.v).u
    full = findfirst(>(10), v)   # 10 V gate voltage
    on_resistance = d[full] / sol(t[full], idxs = m.device.d.i)
    return (; on_resistance, total = 0.1 * t[full], plateau = v[findfirst(<(2.5), d)])
end

"""
    powers(sol, t_end)

Compute the mean power over the last 100 µs before `t_end`, which is 20 switching periods.
"""
function powers(sol, t_end)
    m = sol.prob.f.sys
    value(p) = sol.prob.ps[p]
    t = range(t_end - 1.0e-4, t_end; length = 2_000_001)
    mean(v) = integral(t, sol(t, idxs = v).u) / 1.0e-4
    input = -value(m.supply.V) * mean(m.supply.source.i)
    output, high, low = mean(m.load.p.v * m.load.p.i), mean(m.high.P), mean(m.low.P)
    winding, capacitor = value(m.filter.R_L) * mean(m.filter.inductor.i^2),
        value(m.filter.R_C) * mean(m.filter.capacitor.i^2)
    drive = mean(m.driver_high.P_supply) + mean(m.driver_low.P_supply)
    resistors =
        value(m.driver_high.R_gate) * mean(m.driver_high.g.i^2) +
        value(m.driver_low.R_gate) * mean(m.driver_low.g.i^2)
    # Heat of each mechanism inside the MOSFETs. It equals their terminal power only if the
    # capacitances store and return energy
    channel = mean(m.high.P_channel) + mean(m.low.P_channel)
    diode = mean(m.high.P_diode) + mean(m.low.P_diode)
    inside = channel + diode + mean(m.high.P_gate) + mean(m.low.P_gate)
    loss = input + drive - output
    return (;
        input, output, high, low, winding, drive, channel, diode, loss,
        efficiency = output / (input + drive),
        balance = abs(inside + resistors + winding + capacitor - loss) / loss,
    )
end

function buck(sol)
    isapprox(sol.t[end], 2.0e-3; rtol = 1.0e-6) || error("These results need a run of 2 ms")
    string(sol.retcode) == "Success" || error("The run ended early: $(sol.retcode)")
    m = sol.prob.f.sys
    V_ref = sol.prob.ps[m.controller.V_ref]
    v(t) = sol(t, idxs = m.filter.v_out).u
    after, tail =
        v(range(1.5e-3, 2.0e-3; length = 500_001)),
        v(range(1.9e-3, 2.0e-3; length = 100_001))
    # Mean over one switching period of 5000 points
    total = cumsum(after)
    means = (total[5001:end] .- total[1:(end - 5000)]) ./ 5000
    return (;
        lowest = minimum(after), highest = maximum(after),
        lowest_mean = minimum(means),
        step_error = maximum(abs, after .- V_ref) / V_ref,
        final_error = maximum(abs, tail .- V_ref) / V_ref,
        ripple = maximum(tail) - minimum(tail),
        highest_start = maximum(v(range(0, 1.5e-3; length = 1_500_001))),
        peak_inductor = maximum(
            sol(range(0, 2.0e-3; length = 2_000_001), idxs = m.filter.inductor.i).u,
        ),
        light = powers(sol, 1.5e-3), full = powers(sol, 2.0e-3),
    )
end
