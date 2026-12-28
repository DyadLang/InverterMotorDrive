"""
    solve_time(name, analysis; limits...)

Time the whole analysis and its solve alone, each as the shortest of three repeated runs.

The solve uses the solver and tolerances of the analysis.
"""
function solve_time(name, analysis; limits...)
    sol = analysis().sol
    total = minimum(@elapsed(analysis()) for _ in 1:3)
    solve = parentmodule(typeof(sol.prob)).solve
    # The same problem, solver and tolerances as the analysis. The step counts must agree
    # within 2 %
    again() = solve(sol.prob, sol.alg; abstol = 1.0e-6, reltol = 1.0e-6, limits...)
    repeat = again()
    isapprox(repeat.stats.naccept, sol.stats.naccept; rtol = 0.02) ||
        error("$name: $(repeat.stats.naccept) steps, not $(sol.stats.naccept)")
    seconds = minimum(@elapsed(again()) for _ in 1:3)
    simulated = 1.0e3 * (sol.t[end] - sol.t[1])
    println(
        name,
        ": total ",
        total,
        " s, solve ",
        seconds,
        " s, steps ",
        sol.stats.naccept,
        ", rejected ",
        sol.stats.nreject,
    )
    return Dict(
        "name" => name, "simulated_ms" => simulated, "steps" => sol.stats.naccept,
        "rejected" => sol.stats.nreject, "total_s" => total, "solve_s" => seconds
    )
end
