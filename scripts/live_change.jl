# Times the live change: from the edited bridge line to the result, in one running session.
#
# Run it in a copy of this library that holds MyDrive.dyad in dyad/Examples, with the drive
# `MyDrive` and its analysis `MyTorqueStep`. It uses the averaged bridge and extends
# PartialDriveData. Set DYAD to the command that starts the Dyad compiler. The script
# changes the file.
using InverterMotorDriveDemo
const IMD = InverterMotorDriveDemo.Examples
const ROOT = pkgdir(InverterMotorDriveDemo)
const SOURCE = joinpath(ROOT, "dyad", "Examples", "MyDrive.dyad")

average(x) = sum(x) / length(x)
function report(name, sol)
    m, t = sol.prob.f.sys, range(0.02, 0.025; length = 50_001)
    x = sol(t, idxs = m.motor.tau_em).u
    return println(
        name, ": mean torque ", average(x), " N m, ripple ", maximum(x) - minimum(x),
        " N m, inverter loss ",
        average(sol(t, idxs = m.bridge.P_loss).u), " W"
    )
end

"""
    change(name, from, to)

Change `from` to `to` in the source, compile, and load and run the result.
"""
function change(name, from, to)
    text = read(SOURCE, String)
    occursin(from, text) || error("No $from in $SOURCE")
    start = time()
    write(SOURCE, replace(text, from => to))
    run(
        pipeline(
            Cmd([split(ENV["DYAD"]); "compile"; ROOT]);
            stdout = devnull,
            stderr = devnull,
        ),
    )
    compiled = time()
    Base.include(IMD, joinpath(ROOT, "generated", "Examples", "MyDrive_definition.jl"))
    Base.include(IMD, joinpath(ROOT, "generated", "Examples", "MyTorqueStep_definition.jl"))
    sol = Base.invokelatest(() -> IMD.MyTorqueStep().sol)
    done = time()
    Base.invokelatest(report, name, sol)
    return println(
        "  Dyad compile ",
        round(compiled - start; digits = 1),
        " s, from the edit to the result ",
        round(done - start; digits = 1),
        " s",
    )
end

report("averaged, 10 kHz", IMD.MyTorqueStep().sol)
change("IGBT, 10 kHz", "AveragedBridge", "IGBTBridge")
change("IGBT, 16 kHz", "PartialDriveData()", "PartialDriveData(f_sw = 16e3)")
change("SiC, 16 kHz", "IGBTBridge", "SiCBridge")
change("SiC, 10 kHz", "PartialDriveData(f_sw = 16e3)", "PartialDriveData()")
