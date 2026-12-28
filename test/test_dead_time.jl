module DeadTimeTests

using InverterMotorDriveDemo
using Test

@testset "Loss of the buck converter at six dead times" begin
    # Each run has its own process, because two models can't be built at the same time in
    # one process
    function dead_time(n, limits = "")
        code = """
        using InverterMotorDriveDemo
        include(joinpath(pkgdir(InverterMotorDriveDemo), "scripts", "buck_metrics.jl"))
        const IMD = InverterMotorDriveDemo.Examples
        r = buck(IMD.SynchronousBuckTransient(; t_dead = $n * 1e-9, $limits).sol)
        x = (r.full.loss, r.full.diode, r.full.balance, r.step_error, r.final_error)
        println("result ", join(x, " "))"""
        julia = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project())`
        lines = readlines(`$julia -e $code`)
        loss, diode, balance, step_error, final_error =
            parse.(Float64, split(only(filter(startswith("result "), lines)))[2:end])
        return (; loss, diode, balance, step_error, final_error)
    end
    settings = [0, 5, 10, 20, 40, 100]
    jobs = [[(n, "") for n in settings]; (10, "abstol = 1e-7, reltol = 1e-7")]
    results =
        asyncmap(job -> dead_time(job...), jobs; ntasks = clamp(Sys.CPU_THREADS ÷ 2, 1, 7))
    runs, tight = Dict(zip(settings, results)), results[end]
    @test argmin(n -> runs[n].loss, settings) == 10
    @test runs[0].loss > 4 * runs[10].loss
    @test all(r -> r.step_error < 0.05 && r.final_error < 0.01, results)
    @test all(r -> r.balance < 1.0e-3, results)
    # Extra diode loss by hand: two dead times in each period, 10 A at 0.75 V
    @test runs[100].diode - runs[40].diode ≈ 2 * 0.75 * 10 * 60.0e-9 * 200.0e3 rtol = 0.05
    # Tighter tolerances give the same loss
    @test tight.loss ≈ runs[10].loss rtol = 0.01
end

end
