module SurrogateTests

using InverterMotorDriveDemo
using Test

include(joinpath(pkgdir(InverterMotorDriveDemo), "scripts", "save_surrogate.jl"))
@testset "The surrogate on profiles that the fit never used" begin
    profiles = surrogate_profiles("check")
    runs = compare.(profiles)
    errors = current_error.(runs)
    @test 100rms(reduce(vcat, errors)) < 2.0
    @test 100maximum(rms, errors) < 3.5
    # An untrained check: the block without its dynamics would follow the request at once
    lag = runs[1].request .- runs[1].full.torque
    @test rms(runs[1].block.torque .- runs[1].full.torque) < 0.3 * rms(lag)
    # The saved run of the switching drive is still what the model gives
    (; levels, w_start, w_end) = profiles[1]
    sol = IMD.ProfileDriveTransient(; levels, w_start, w_end).sol
    t = range(0.02, 0.02 + 1 / 16.0e3; length = 2001)
    full = sol.prob.f.sys
    y = sol(t, idxs = full.motor.i_q).u
    @test (sum(y) - (y[1] + y[end]) / 2) / 2000 ≈ runs[1].full.i_q[321] atol = 0.02
    # Outputs of the block against the switching drive: loss, and phase currents averaged
    # over each period
    @test sum(runs[1].block.loss) ≈ sum(runs[1].full.loss) rtol = 0.03
    block = IMD.SurrogateBenchTransient(; levels, w_start, w_end).sol
    drive = block.prob.f.sys.drive
    middle = (100.5:639.5) ./ 16.0e3
    for (a, b) in (
            (drive.i_a, full.current_sensor.i_a),
            (drive.i_b, full.current_sensor.i_b),
            (drive.i_c, full.current_sensor.i_c),
        )
        means = [
            sum(
                sol(
                    range(x - 0.5 / 16.0e3, x + 0.5 / 16.0e3; length = 101)[1:(end - 1)],
                    idxs = b,
                ).u,
            ) / 100 for x in middle
        ]
        @test rms(block(middle, idxs = a).u .- means) < 0.04 * 65.8
    end
end

end
