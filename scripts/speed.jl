# Separates the time to build a model from the time to solve it, and saves both in ../runs/speed.json.
# Every number is the shortest of three repeated runs, after compilation.
#
#     julia +dyad-3.6.0 --project=. scripts/speed.jl
using InverterMotorDrive, JSON
const IMD = InverterMotorDrive
include("solve_time.jl")

rows = [solve_time("Averaged bridge, 10 kHz", IMD.AveragedTransient),
        solve_time("Switching bridge, SiC, 10 kHz", IMD.SwitchingTransient; dtmax = 5e-7),
        solve_time("Switching bridge, SiC, 20 kHz", () -> IMD.SwitchingTransient(; f_sw = 20e3); dtmax = 5e-7),
        solve_time("Buck converter at device level, 200 kHz", IMD.BuckTransient)]
write(joinpath(@__DIR__, "..", "runs", "speed.json"), JSON.json(rows, 1))
