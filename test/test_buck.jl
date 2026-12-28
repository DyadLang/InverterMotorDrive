module BuckTests

using InverterMotorDriveDemo
using Test

const IMD = InverterMotorDriveDemo.Examples
include(joinpath(pkgdir(InverterMotorDriveDemo), "scripts", "buck_metrics.jl"))
@testset "The MOSFET against its datasheet" begin
    r = recovery(IMD.RecoveryBenchTransient().sol)
    @test 1.0e9r.charge ≈ 196 rtol = 0.1
    @test 1.0e9r.time ≈ 23.1 rtol = 0.1
    g = gate_charge(IMD.GateChargeBenchTransient().sol)
    @test 1.0e9g.total ≈ 40 rtol = 0.1
    @test g.plateau ≈ 5.0 rtol = 0.1
    @test 1.0e3g.on_resistance ≈ 3.8 rtol = 0.05
end
@testset "Buck converter from a cold start, with the default solver settings" begin
    sol = IMD.SynchronousBuckTransient().sol
    @test string(sol.retcode) == "Success"
    r = buck(sol)
    @test r.step_error < 0.05
    @test r.final_error < 0.01
    @test r.highest_start < 12 * 1.01
    # Regression values of the voltage dip and the ripple
    @test 12 - r.lowest_mean ≈ 0.296 rtol = 0.1
    @test r.ripple ≈ 0.0341 rtol = 0.05
    for p in (r.light, r.full)
        @test p.balance < 1.0e-3
    end
    @test r.full.winding ≈ 0.508 rtol = 0.01
    # By hand at 10 A: conduction and dead time 1.02 W, output charge 61.4 nC * 48 V * 200
    # kHz = 0.59 W and gate charge 0.17 W. Reverse recovery adds at most tau * 10 A * 48 V *
    # 200 kHz = 1.06 W. A run with almost no recovery loses 1.98 W, so the lower limit also
    # fails without recovery
    @test 2.2 < r.full.loss < 1.05 * 2.84
    @test 0.95 < r.full.efficiency < 0.99
    tight = buck(IMD.SynchronousBuckTransient(; abstol = 1.0e-8, reltol = 1.0e-8).sol)
    @test tight.lowest ≈ r.lowest atol = 1.0e-3
    @test tight.full.loss ≈ r.full.loss rtol = 0.005
end

end
