module LoopTests

using InverterMotorDriveDemo
using Test

const IMD = InverterMotorDriveDemo.Examples
average(x) = sum(x) / length(x)

# Regression values of the phase margin of the q-axis loop
const REFERENCE_MARGIN = Dict(
    10.0e3 => 53.32, 12.0e3 => 58.24, 16.0e3 => 64.52, 20.0e3 => 68.37,
)

include(joinpath(pkgdir(InverterMotorDriveDemo), "scripts", "margins.jl"))
@testset "Phase margin of both current loops" begin
    for f_sw in (10.0e3, 12.0e3, 16.0e3, 20.0e3)
        q, d = (
            classical_margins(analysis(; f_sw).S)[1] for
                analysis in (IMD.CurrentLoopQAxisMargins, IMD.CurrentLoopDAxisMargins)
        )
        @test q ≈ REFERENCE_MARGIN[f_sw] atol = 0.5
        @test d >= q >= 45
    end
end
@testset "The sampled controller and the margin model agree on the torque step" begin
    for f_sw in (10.0e3, 16.0e3)
        a, c = IMD.MotorDriveTransient(; f_sw).sol, IMD.CurrentLoopTransient(; f_sw).sol
        t = 4.5e-3:5.0e-6:0.025
        x, y = a(t, idxs = a.prob.f.sys.motor.i_q).u, c(t, idxs = c.prob.f.sys.motor.i_q).u
        @test maximum(x) ≈ maximum(y) rtol = 0.05
        @test x[end] ≈ y[end] atol = 0.2
        @test sqrt(average(abs2.(x .- y)[t .<= 0.01])) < 3
    end
end

end
