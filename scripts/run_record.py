"""Collects ../runs/*.metrics.json in ../runs/run_record.json and checks the acceptance numbers.

    python3 scripts/run_record.py MODEL_HASHES.json [--tests-passed]

MODEL_HASHES.json maps each model name to its hash. Run every case of scripts/save_runs.jl first.
"""
import datetime, json, operator, pathlib, platform, re, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
DEMO, RUNS = HERE.parent, HERE.parent / "runs"
OPS = {"<": operator.lt, "<=": operator.le, ">": operator.gt, ">=": operator.ge, "==": operator.eq}
hashes = json.loads(pathlib.Path(sys.argv[1]).read_text())
if not all(re.fullmatch("[0-9a-f]{16,64}", h) for h in hashes.values()):
    sys.exit("The first argument must be a file with one hash per model")

sys.path.insert(0, str(HERE))
import buck_reference
import reference

load = lambda n: json.loads((RUNS / f"{n}.metrics.json").read_text())
value = lambda r, k: r["metrics"][k]["value"]
DEVICES, FREQUENCIES = ("sic", "igbt"), (10, 12, 16, 20)
MODELS = {"sic": "SwitchingMotorDrive", "igbt": "IGBTMotorDrive"}
CASES = [f"{d}_{k}k" for d in DEVICES for k in FREQUENCIES]
DEAD_TIME = [f"buck_dead_{n}ns" for n in (0, 5, 10, 20, 40, 100)]
PROFILES = [f"surrogate_check_{k}" for k in range(1, 9)] + ["profile_switching", "profile_surrogate"]
runs = []
for n in ["averaged_10k"] + CASES + ["loop_10k", "margins", "buck", "recovery", "gate_charge", "surrogate"] + DEAD_TIME + PROFILES:
    r = load(n)
    r["model"] = r.pop("component").split(".")[-1]
    r["model_hash"] = hashes[r["model"]]
    if (RUNS / f"{n}.csv").exists():
        r["csv"] = f"{n}.csv"
    runs.append(r)
by_id = {r["id"]: r for r in runs}
by_id["buck"]["metrics"]["solver_steps_thousand"] = {"value": value(by_id["buck"], "solver_steps") / 1000, "unit": "thousand"}

averaged, switching = by_id["averaged_10k"], by_id["sic_10k"]
difference = 100 * abs(value(switching, "mean_torque") / value(averaged, "mean_torque") - 1)
runs.append({"id": "comparison", "model": "SwitchingMotorDrive", "model_hash": hashes["SwitchingMotorDrive"], "csv": "sic_10k.csv",
             "inputs": {"f_sw": 10e3}, "metrics": {"mean_torque_difference_percent": {"value": difference, "unit": "%"},
             "step_peak_difference": {"value": abs(value(by_id["loop_10k"], "peak_i_q_sampled") - value(by_id["loop_10k"], "peak_i_q_continuous")), "unit": "A"}}})
for d in DEVICES:
    for k in FREQUENCIES:
        ref, run = reference.simulate(k * 1e3, d), by_id[f"{d}_{k}k"]
        percent = lambda name: {"value": 100 * abs(value(run, name) / ref[name] - 1), "unit": "%"}
        runs.append({"id": f"reference_{d}_{k}k", "kind": "reference", "source": "scripts/reference.py", "inputs": {"f_sw": k * 1e3}, "metrics": {
            "torque_ripple": {"value": ref["torque_ripple"], "unit": "N m"}, "mean_torque": {"value": ref["mean_torque"], "unit": "N m"},
            "inverter_loss": {"value": ref["inverter_loss"], "unit": "W"},
            "ripple_difference_percent": percent("torque_ripple"), "loss_difference_percent": percent("inverter_loss")}})
        # Datasheet values for a hot device. A check in Python only, not a Dyad run
        hot = reference.simulate(k * 1e3, d + "_hot")
        runs.append({"id": f"hot_{d}_{k}k", "kind": "reference", "source": "scripts/reference.py --hot", "inputs": {"f_sw": k * 1e3},
                     "metrics": {"inverter_loss": {"value": hot["inverter_loss"], "unit": "W"}}})
by_id = {r["id"]: r for r in runs}

# One table for the device and frequency decision. It also holds the runs that have no curve of their own
with open(RUNS / "frequency.csv", "w") as f:
    print("f_khz,sic_ripple_percent,igbt_ripple_percent,sic_loss_w,igbt_loss_w,sic_loss_python_w,igbt_loss_python_w,phase_margin_deg", file=f)
    for k in FREQUENCIES:
        row = [k] + [value(by_id[f"{d}_{k}k"], m) for m in ("torque_ripple_percent", "inverter_loss") for d in DEVICES]
        row += [value(by_id[f"reference_{d}_{k}k"], "inverter_loss") for d in DEVICES] + [value(by_id["margins"], f"phase_margin_{k}k")]
        print(*(round(v, 4) for v in row), sep=",", file=f)
# The Python loss of both devices in one list, for the chart in the deck
with open(RUNS / "loss_check.csv", "w") as f:
    print("f_khz,inverter_loss_w", file=f)
    for n in CASES:
        print(n.split("_")[1][:-1], round(value(by_id[f"reference_{n}"], "inverter_loss"), 4), sep=",", file=f)
runs.append({"id": "loss_check", "kind": "reference", "source": "scripts/reference.py", "csv": "loss_check.csv", "inputs": {}, "metrics": {}})
curve = []
low, _ = buck_reference.load_step(curve=curve)
# The load step at a larger scale, from both models
with open(RUNS / "buck_reference.csv", "w") as f:
    print("t_ms,v_out", file=f)
    for t, v in curve[::100]:
        if 1.45e-3 <= t <= 1.8e-3:
            print(round(1e3 * t, 5), round(v, 6), sep=",", file=f)
lines = (RUNS / "buck.csv").read_text().splitlines()
(RUNS / "buck_step.csv").write_text("\n".join(lines[:1] + [l for l in lines[1:] if 1.45 <= float(l.split(",")[0]) <= 1.8]) + "\n")
runs.append({**by_id["buck"], "id": "buck_step", "csv": "buck_step.csv"})
runs.append({"id": "buck_reference", "kind": "reference", "source": "scripts/buck_reference.py", "csv": "buck_reference.csv", "inputs": {}, "metrics": {
    "lowest_mean_after_step": {"value": low, "unit": "V"},
    "dip_difference_percent": {"value": 100 * abs((12 - value(by_id["buck"], "lowest_mean_after_step")) / (12 - low) - 1), "unit": "%"},
    "phase_margin": {"value": buck_reference.margin()[1], "unit": "deg"}, "crossover": {"value": buck_reference.margin()[0] / 1e3, "unit": "kHz"}}})
with open(RUNS / "dead_time.csv", "w") as f:
    print("t_dead_ns,loss_w,channel_heat_w,diode_heat_w", file=f)
    for n in DEAD_TIME:
        print(round(1e9 * by_id[n]["inputs"]["t_dead"]), *(round(value(by_id[n], m), 4) for m in ("loss_10A", "channel_heat_10A", "diode_heat_10A")), sep=",", file=f)
worst = lambda name: {"value": max(value(by_id[f"reference_{n}"], name) for n in CASES), "unit": "%"}
runs.append({"id": "frequency", "model": "SwitchingMotorDrive", "model_hash": hashes["SwitchingMotorDrive"], "csv": "frequency.csv",
             "inputs": {"f_sw": [1e3 * k for k in FREQUENCIES]}, "metrics": {
                 "worst_ripple_difference_percent": worst("ripple_difference_percent"),
                 "worst_loss_difference_percent": worst("loss_difference_percent")}})
runs.append({"id": "dead_time", "model": "SynchronousBuck", "model_hash": hashes["SynchronousBuck"], "csv": "dead_time.csv",
             "inputs": {"t_dead": [by_id[n]["inputs"]["t_dead"] for n in DEAD_TIME]}, "metrics": {
                 "best_dead_time_10A": {"value": 1e9 * min((by_id[n] for n in DEAD_TIME), key=lambda r: value(r, "loss_10A"))["inputs"]["t_dead"], "unit": "ns"},
                 "best_dead_time_5A": {"value": 1e9 * min((by_id[n] for n in DEAD_TIME), key=lambda r: value(r, "loss_5A"))["inputs"]["t_dead"], "unit": "ns"},
                 "worst_step_error_percent": {"value": max(value(by_id[n], "largest_step_error_percent") for n in DEAD_TIME), "unit": "%"},
                 "worst_final_error_percent": {"value": max(value(by_id[n], "final_error_percent") for n in DEAD_TIME), "unit": "%"}}})
by_id["profile_surrogate"]["metrics"]["speedup"] = {"value": value(by_id["profile_switching"], "solve_time_ms") / value(by_id["profile_surrogate"], "solve_time_ms"), "unit": "-"}
for r in runs:
    r.setdefault("csv", "frequency.csv")
# A close look at the ripple: the first 2 ms of the last electrical period
for n in ["averaged_10k"] + CASES:
    lines = (RUNS / f"{n}_steady.csv").read_text().splitlines()
    rows = [[float(x) for x in l.split(",")] for l in lines[1:]]
    # The loss has a short pulse in each dead time, so its average over two switching periods is also saved
    t, p = [r[0] for r in rows], [r[-1] for r in rows]
    window, total = 2 / by_id[n]["inputs"]["f_sw"] * 1e3, [0.0]
    for k in range(1, len(t)):
        total.append(total[-1] + (t[k] - t[k - 1]) * (p[k] + p[k - 1]) / 2)
    step = t[1] - t[0]
    def integral(x):
        k = min(int((x - t[0]) / step), len(t) - 2)
        return total[k] + (total[k + 1] - total[k]) * (x - t[k]) / step
    kept = [r + [(integral(r[0] + window / 2) - integral(r[0] - window / 2)) / window] for r in rows if 20.1 <= r[0] <= 22.1]
    (RUNS / f"{n}_close.csv").write_text("\n".join([lines[0] + ",inverter_loss_mean"] + [",".join(f"{x:.7g}" for x in r) for r in kept]) + "\n")
    runs.append({**by_id[n], "id": f"{n}_close", "csv": f"{n}_close.csv"})
by_id = {r["id"]: r for r in runs}

ok = True
for a in json.loads((DEMO / "demo.json").read_text())["acceptance"]:
    v = value(by_id[a["run"]], a["metric"])
    met = OPS[a["op"]](v, a["value"])
    ok &= met
    print("met    " if met else "NOT MET", a["run"], a["metric"], round(v, 4), a["op"], a["value"])
library = HERE.parent.parent / "ElectricDriveComponents"
git = lambda *a: subprocess.run(["git", "-C", str(library), *a], capture_output=True, text=True, check=True).stdout.strip()
kernel = re.search(r'kernel = "(.*?)"', (HERE.parent / "Project.toml").read_text())[1]
record = {"dyad_version": kernel, "platform": platform.system(), "date": datetime.date.today().isoformat(),
          "library_commit": git("rev-parse", "HEAD"), "library_clean": not git("status", "--porcelain"),
          "tests": {"passed": "--tests-passed" in sys.argv, "log": "runs/tests.log"}, "runs": runs,
          "models": [{"id": n, "component": f"InverterMotorDrive.{n}", "library": ".", "screenshots": []}
                     for n in ("MotorDrive", "SwitchingMotorDrive", "IGBTMotorDrive", "CurrentLoop", "SynchronousBuck", "RecoveryBench", "GateChargeBench", "DriveSurrogate", "SurrogateBench", "ProfileDrive")]}
old = json.loads((RUNS / "run_record.json").read_text()) if (RUNS / "run_record.json").exists() else {}
for m in record["models"]:
    m["screenshots"] = next((o["screenshots"] for o in old.get("models", []) if o["id"] == m["id"]), [])
(RUNS / "run_record.json").write_text(json.dumps(record, indent=1) + "\n")
sys.exit(0 if ok else 1)
