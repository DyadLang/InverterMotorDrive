module SwapTests

using InverterMotorDriveDemo
using Test

const IMD = InverterMotorDriveDemo.Examples
include("steady.jl")

# Regression values of the torque ripple and the inverter loss. They detect a change of the
# model and validate nothing
const SIC = Dict(
    10.0e3 => (4.202, 133.4),
    12.0e3 => (3.475, 135.2),
    16.0e3 => (2.678, 138.9),
    20.0e3 => (2.184, 142.7),
)
const IGBT = Dict(
    10.0e3 => (4.254, 227.9),
    12.0e3 => (3.557, 236.5),
    16.0e3 => (2.731, 253.9),
    20.0e3 => (2.226, 271.2),
)

@testset "Swap the averaged bridge for the switching one" begin
    a = IMD.MotorDriveTransient().sol
    s = IMD.SwitchingMotorDriveTransient().sol
    @test string(a.retcode) == string(s.retcode) == "Success"
    x, y = steady(a), steady(s)
    @test x.mean ≈ 32 rtol = 0.005
    @test abs(y.mean - x.mean) / x.mean < 0.02
    @test x.ripple / x.mean < 0.01
    @test y.ripple / y.mean > 0.1
    @test y.ripple ≈ SIC[10.0e3][1] rtol = 0.03
    @test gate_edges(y) == 12 * 50
    # Phase currents sum to zero, and the DC power covers the shaft power and the losses
    i = [y.at(v) for v in (y.m.motor.a.i, y.m.motor.b.i, y.m.motor.c.i)]
    @test maximum(abs, sum(i)) < 1.0e-6
    p_dc = 400 * average(y.at(y.m.bridge.dc_p.i))
    p_shaft = y.mean * 3000 * 2pi / 60
    p_copper = 0.05 * average(sum(abs2.(k) for k in i))
    @test p_dc ≈ p_shaft + p_copper + average(y.at(y.m.bridge.P_cond)) rtol = 0.002
    # Conduction loss by hand: 1.5*R_on*i^2, plus a little for the diodes in the dead time
    by_hand = 1.5 * 19.0e-3 * average(y.at(y.m.motor.i_d) .^ 2 .+ y.at(y.m.motor.i_q) .^ 2)
    @test by_hand < average(y.at(y.m.bridge.P_cond)) < by_hand + 12
    # Switching loss by hand: mean of |i| over a sine in three phases is 6/pi times its peak
    @test average(y.at(y.m.bridge.P_sw)) ≈ 6 / pi * 10.0e3 * 3.93e-6 * 65.8 rtol = 0.01
    after = range(4.5e-3, 0.025; length = 20_001)
    @test maximum(
        hypot.(s(after, idxs = y.m.motor.i_d).u, s(after, idxs = y.m.motor.i_q).u),
    ) < 90
end

end
