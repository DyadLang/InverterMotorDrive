# Runs the switching drive with other data than the defaults, and saves the ripple and the
# loss in ../runs. The cases are independent, so they can run at the same time:
#
#     julia +dyad-3.6.0 --project=. scripts/save_variants.jl hot_sic_16k
#
# Without a case it runs all of them.
using InverterMotorDriveDemo, JSON
const IMD = InverterMotorDriveDemo.Examples
const RUNS = joinpath(@__DIR__, "..", "runs")
const RPM = 2pi / 60

# Datasheet values at 175 °C. The SiC datasheet gives the switching energy at 25 °C only, so
# that value stays
hot_sic(m) = [m.bridge.R_on => 24.0e-3]
hot_igbt(m) = [
    m.bridge.V_on => 1.015,
    m.bridge.R_on => 16.9e-3,
    m.bridge.V_f => 0.75,
    m.bridge.R_f => 12.7e-3,
    m.bridge.E_sw => 4.15e-3 / 75,
]
const CASES = Dict(
    "hot_sic_16k" =>
        (IMD.SwitchingMotorDriveTransient, "SwitchingMotorDrive", 16.0e3, hot_sic),
    "hot_igbt_16k" => (IMD.IGBTMotorDriveTransient, "IGBTMotorDrive", 16.0e3, hot_igbt),
    "igbt_5k" => (IMD.IGBTMotorDriveTransient, "IGBTMotorDrive", 5.0e3, m -> []),
    "sic_13_2k" =>
        (IMD.SwitchingMotorDriveTransient, "SwitchingMotorDrive", 13.2e3, m -> []),
    "sic_13_4k" =>
        (IMD.SwitchingMotorDriveTransient, "SwitchingMotorDrive", 13.4e3, m -> []),
    "low_Lq_20" => (
        IMD.SwitchingMotorDriveTransient,
        "SwitchingMotorDrive",
        16.0e3,
        m -> [m.Lq => 0.32e-3],
    ),
    "low_Lq_30" => (
        IMD.SwitchingMotorDriveTransient,
        "SwitchingMotorDrive",
        16.0e3,
        m -> [m.Lq => 0.28e-3],
    ),
    "speed_1500" => (
        IMD.SwitchingMotorDriveTransient,
        "SwitchingMotorDrive",
        16.0e3,
        m -> [m.w_bench => 1500RPM],
    ),
    "speed_4500" => (
        IMD.SwitchingMotorDriveTransient,
        "SwitchingMotorDrive",
        16.0e3,
        m -> [m.w_bench => 4500RPM],
    ),
    "speed_5500" => (
        IMD.SwitchingMotorDriveTransient,
        "SwitchingMotorDrive",
        16.0e3,
        m -> [m.w_bench => 5500RPM],
    )
)

for id in (isempty(ARGS) ? sort(collect(keys(CASES))) : ARGS)
    analysis, component, f_sw, change = CASES[id]
    sol = analysis(; f_sw).sol
    values = change(sol.prob.f.sys)
    if !isempty(values)
        tools = parentmodule(typeof(sol.prob))
        # The same solver, tolerances and step limit as the analysis
        sol = tools.solve(
            tools.remake(sol.prob; p = values),
            sol.alg;
            abstol = 1.0e-6,
            reltol = 1.0e-6,
            dtmax = 5.0e-7,
        )
    end
    string(sol.retcode) == "Success" || error("$id: $(sol.retcode)")
    m = sol.prob.f.sys
    t = range(0.02, 0.025; length = 50_001)[1:(end - 1)]
    at(v) = sol(t, idxs = v).u
    average(x) = sum(x) / length(x)
    tau = at(m.motor.tau_em)
    metric(value, unit) = Dict("value" => value, "unit" => unit)
    metrics = Dict(
        "mean_torque" => metric(average(tau), "N m"),
        "torque_ripple" => metric(maximum(tau) - minimum(tau), "N m"),
        "torque_ripple_percent" =>
            metric(100 * (maximum(tau) - minimum(tau)) / average(tau), "%"),
        "conduction_loss" => metric(average(at(m.bridge.P_cond)), "W"),
        "switching_loss" => metric(average(at(m.bridge.P_sw)), "W"),
        "inverter_loss" => metric(average(at(m.bridge.P_loss)), "W")
    )
    inputs =
        merge(Dict{String, Any}("f_sw" => f_sw), Dict(string(k) => v for (k, v) in values))
    write(
        joinpath(RUNS, "$id.metrics.json"),
        JSON.json(
            Dict(
                "id" => id,
                "component" => "InverterMotorDriveDemo.Examples.$component",
                "inputs" => inputs,
                "metrics" => metrics,
            ),
            1,
        ),
    )
    println(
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
