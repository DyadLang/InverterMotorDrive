# Separates the time to build a model from the time to solve it, and saves both in
# ../runs/speed.json. Every number is the shortest of three repeated runs, after
# compilation.
#
#     julia +dyad-3.6.0 --project=. scripts/speed.jl
using InverterMotorDriveDemo, JSON
const IMD = InverterMotorDriveDemo.Examples
include("solve_time.jl")

rows = [
    solve_time("Averaged bridge, 10 kHz", IMD.MotorDriveTransient),
    solve_time(
        "Switching bridge, SiC, 10 kHz",
        IMD.SwitchingMotorDriveTransient;
        dtmax = 5.0e-7,
    ),
    solve_time(
        "Switching bridge, SiC, 20 kHz",
        () -> IMD.SwitchingMotorDriveTransient(; f_sw = 20.0e3);
        dtmax = 5.0e-7,
    ),
    solve_time("Buck converter at device level, 200 kHz", IMD.SynchronousBuckTransient),
]
write(joinpath(@__DIR__, "..", "runs", "speed.json"), JSON.json(rows, 1))
