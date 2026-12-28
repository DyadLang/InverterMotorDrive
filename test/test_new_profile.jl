module NewProfileTests

using InverterMotorDriveDemo
using Test

include(joinpath(pkgdir(InverterMotorDriveDemo), "scripts", "save_surrogate_profiles.jl"))
@testset "Both models on a profile that is in neither the fit nor the check" begin
    c = new_profile()
    @test all(
        p -> p.levels != [0, 20, -10, 35, 5, -30, 15, 32],
        [surrogate_profiles("fit"); surrogate_profiles("check")],
    )
    @test rms(current_error(c)) < 0.02
    @test sum(c.block.loss) ≈ sum(c.full.loss) rtol = 0.01
end

end
