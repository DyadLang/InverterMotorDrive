module SettingsTests

using InverterMotorDriveDemo
using Test

const IMD = InverterMotorDriveDemo.Examples
include("steady.jl")

@testset "The ripple doesn't depend on the solver settings" begin
    for (analysis, f_sw) in (
            (IMD.SwitchingMotorDriveTransient, 10.0e3),
            (IMD.SwitchingMotorDriveTransient, 16.0e3),
            (IMD.IGBTMotorDriveTransient, 16.0e3),
        )
        loose = steady(analysis(; f_sw).sol)
        settings = (; abstol = 1.0e-8, reltol = 1.0e-8, dtmax = 2.0e-7)
        tight = steady(analysis(; f_sw, settings...).sol)
        @test loose.ripple ≈ tight.ripple rtol = 0.005
        @test loose.mean ≈ tight.mean rtol = 0.0005
        @test average(loose.at(loose.m.bridge.P_loss)) ≈
            average(tight.at(tight.m.bridge.P_loss)) rtol = 0.0005
        @test gate_edges(loose) == gate_edges(tight)
    end
end
@testset "The solver steps over no pulse at low speed" begin
    # Without its step limit, the current in this run is wrong by up to 7 A
    levels, w_start, w_end = [0.0, 6, -26, 30, -36, 6, -26, 30], 90.0, 20.0
    currents(; limits...) = begin
        sol = IMD.ProfileDriveTransient(; levels, w_start, w_end, limits...).sol
        sol(range(0, 0.04; length = 20_001), idxs = sol.prob.f.sys.motor.i_q).u
    end
    @test maximum(abs, currents() .- currents(; dtmax = 2.0e-7)) < 0.05
end

end
