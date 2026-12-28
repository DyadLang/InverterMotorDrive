module DeviceTests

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

@testset "Two real devices at four switching frequencies" begin
    for (analysis, reference, energy, within_budget) in (
                (IMD.SwitchingMotorDriveTransient, SIC, 177.0e-6 / 45, true),
                (IMD.IGBTMotorDriveTransient, IGBT, 2.62e-3 / 75, false),
            ),
            f_sw in (10.0e3, 12.0e3, 16.0e3, 20.0e3)

        s = steady(analysis(; f_sw).sol)
        ripple, loss = reference[f_sw]
        total = average(s.at(s.m.bridge.P_loss))
        @test s.ripple ≈ ripple rtol = 0.03
        @test total ≈ loss rtol = 0.005
        # Switching loss by hand, from the datasheet energy per ampere
        @test average(s.at(s.m.bridge.P_sw)) ≈ 6 / pi * f_sw * energy * 65.8 rtol = 0.01
        @test (s.ripple / s.mean <= 0.1) == (f_sw >= 16.0e3)
        @test (total <= 200) == within_budget
        @test gate_edges(s) == 12 * round(Int, 0.005 * f_sw)
    end
end
@testset "Conduction voltage of each device at the simulated current" begin
    # Datasheet points at 25 °C. MOSFET: 19 mΩ. IGBT: 1.34 V at 40 A and 1.60 V at 75 A.
    # Diode of the IGBT: 1.25 V at 20 A and 1.80 V at 75 A
    line(i, (i1, v1), (i2, v2)) = v1 + (v2 - v1) * (i - i1) / (i2 - i1)
    for (analysis, forward, diode) in
        (
            (IMD.SwitchingMotorDriveTransient, i -> 0.019i, i -> 4.7),
            (
                IMD.IGBTMotorDriveTransient,
                i -> line(i, (40, 1.34), (75, 1.6)),
                i -> line(i, (20, 1.25), (75, 1.8)),
            ),
        )
        s = steady(analysis().sol)
        leg = s.m.bridge.leg_a
        i = abs.(s.at(leg.i_out))
        high = i .> 20
        @test maximum(abs, (s.at(leg.v_switch) .- forward.(i))[high]) < 0.01
        @test maximum(abs, (s.at(leg.v_diode) .- diode.(i))[high]) < 0.01
    end
end

end
