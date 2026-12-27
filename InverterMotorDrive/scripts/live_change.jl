# Times the live change: from the edited bridge line to the result, in one running session.
#
# Run it in a copy of this library that holds dyad/my_drive.dyad from by-hand.md, with the averaged
# bridge. Set DYAD to the command that starts the Dyad compiler. The script changes the file.
using InverterMotorDrive
const IMD = InverterMotorDrive
const ROOT = pkgdir(IMD)
const SOURCE = joinpath(ROOT, "dyad", "my_drive.dyad")
occursin("AveragedBridge", read(SOURCE, String)) || error("Start with the averaged bridge in $SOURCE")

ripple(sol) = (x = sol(0.02:1e-7:0.025, idxs = sol.prob.f.sys.motor.tau_em).u; maximum(x) - minimum(x))
println("averaged: ripple ", ripple(IMD.MyTorqueStep().sol), " N m")

edit = time()
write(SOURCE, replace(read(SOURCE, String), "AveragedBridge" => "SwitchingBridge"))
run(pipeline(Cmd([split(ENV["DYAD"]); "compile"; ROOT]); stdout = devnull, stderr = devnull))
compiled = time()
Base.include(IMD, joinpath(ROOT, "generated", "MyDrive_definition.jl"))
Base.include(IMD, joinpath(ROOT, "generated", "MyTorqueStep_definition.jl"))
sol = Base.invokelatest(() -> IMD.MyTorqueStep().sol)
done = time()
println("switching: ripple ", Base.invokelatest(ripple, sol), " N m")
println("Dyad compile: ", round(compiled - edit; digits = 1), " s")
println("from the edit to the result: ", round(done - edit; digits = 1), " s")
