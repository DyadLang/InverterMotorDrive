# Runs the continuous model once, very briefly, while the package is precompiled. The first run in
# a new session is then faster. The clocked models can't run here: their controller code is
# generated at run time, which Julia doesn't allow during precompilation.
@setup_workload begin
    @compile_workload begin
        r = Examples.CurrentLoopTransient(stop = 1e-4)
        r.sol([5e-5], idxs = r.sol.prob.f.sys.motor.tau_em).u
    end
end
