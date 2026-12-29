"""Collects ../runs/*.metrics.json in ../runs/run_record.json and checks the acceptance numbers.

    python3 scripts/run_record.py MODEL_HASHES.json [--tests-passed]

MODEL_HASHES.json maps each model name to its hash. Run every case of scripts/save_runs.jl first.
"""
import datetime, json, operator, pathlib, platform, re, sys

HERE = pathlib.Path(__file__).resolve().parent
DEMO, RUNS = HERE.parent, HERE.parent / "runs"
OPS = {"<": operator.lt, "<=": operator.le, ">": operator.gt, ">=": operator.ge, "==": operator.eq}
hashes = json.loads(pathlib.Path(sys.argv[1]).read_text())
if not all(re.fullmatch("[0-9a-f]{16,64}", h) for h in hashes.values()):
    sys.exit("The first argument must be a file with one hash per model")


load = lambda n: json.loads((RUNS / f"{n}.metrics.json").read_text())
value = lambda r, k: r["metrics"][k]["value"]
DEVICES, FREQUENCIES = ("sic", "igbt"), (10, 12, 16, 20)
MODELS = {"sic": "SwitchingMotorDrive", "igbt": "IGBTMotorDrive"}
CASES = [f"{d}_{k}k" for d in DEVICES for k in FREQUENCIES]
DEAD_TIME = [f"buck_dead_{n}ns" for n in (0, 5, 10, 20, 40, 100)]
PROFILES = [f"surrogate_check_{k}" for k in range(1, 9)] + ["profile_switching", "profile_surrogate"]
VARIANTS = ["hot_sic_16k", "hot_igbt_16k", "igbt_5k", "sic_13_2k", "sic_13_4k", "low_Lq_20", "low_Lq_30", "speed_1500", "speed_4500", "speed_5500"]
runs = []
for n in ["averaged_10k"] + CASES + ["loop_10k", "margins", "buck", "recovery", "gate_charge", "surrogate"] + DEAD_TIME + PROFILES + VARIANTS:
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
by_id = {r["id"]: r for r in runs}

# One table for the device and frequency decision. It also holds the runs that have no curve of their own
with open(RUNS / "frequency.csv", "w") as f:
    print("f_khz,sic_ripple_percent,igbt_ripple_percent,sic_loss_w,igbt_loss_w,phase_margin_deg", file=f)
    for k in FREQUENCIES:
        row = [k] + [value(by_id[f"{d}_{k}k"], m) for m in ("torque_ripple_percent", "inverter_loss") for d in DEVICES]
        row += [value(by_id["margins"], f"phase_margin_{k}k")]
        print(*(round(v, 4) for v in row), sep=",", file=f)
with open(RUNS / "dead_time.csv", "w") as f:
    print("t_dead_ns,loss_w,channel_heat_w,diode_heat_w", file=f)
    for n in DEAD_TIME:
        print(round(1e9 * by_id[n]["inputs"]["t_dead"]), *(round(value(by_id[n], m), 4) for m in ("loss_10A", "channel_heat_10A", "diode_heat_10A")), sep=",", file=f)
runs.append({"id": "frequency", "model": "SwitchingMotorDrive", "model_hash": hashes["SwitchingMotorDrive"], "csv": "frequency.csv",
             "inputs": {"f_sw": [1e3 * k for k in FREQUENCIES]}, "metrics": {}})
runs.append({"id": "dead_time", "model": "SynchronousBuck", "model_hash": hashes["SynchronousBuck"], "csv": "dead_time.csv",
             "inputs": {"t_dead": [by_id[n]["inputs"]["t_dead"] for n in DEAD_TIME]}, "metrics": {
                 "best_dead_time_10A": {"value": 1e9 * min((by_id[n] for n in DEAD_TIME), key=lambda r: value(r, "loss_10A"))["inputs"]["t_dead"], "unit": "ns"},
                 "best_dead_time_5A": {"value": 1e9 * min((by_id[n] for n in DEAD_TIME), key=lambda r: value(r, "loss_5A"))["inputs"]["t_dead"], "unit": "ns"},
                 "worst_step_error_percent": {"value": max(value(by_id[n], "largest_step_error_percent") for n in DEAD_TIME), "unit": "%"},
                 "worst_final_error_percent": {"value": max(value(by_id[n], "final_error_percent") for n in DEAD_TIME), "unit": "%"}}})
by_id["profile_surrogate"]["metrics"]["speedup"] = {"value": value(by_id["profile_switching"], "solve_time_ms") / value(by_id["profile_surrogate"], "solve_time_ms"), "unit": "-"}
runs.append({"id": "datasheet_gate", "kind": "reference", "source": "Datasheet of the onsemi NTMFS4D2N10MD, typical total gate charge at 10 V", "csv": "datasheet_gate.csv", "inputs": {}, "metrics": {}})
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
# The registered version of the motor library that Manifest.toml resolved to
library = re.search(r'\[\[deps\.ElectricDriveDemoComponents\]\](.*?)(?=\n\[\[|\Z)', (HERE.parent / "Manifest.toml").read_text(), re.S).group(1)
library = {k: re.search(rf'^{k} = "(.*?)"', library, re.M).group(1) for k in ("version", "git-tree-sha1")}
kernel = re.search(r'kernel = "(.*?)"', (HERE.parent / "Project.toml").read_text())[1]
record = {"dyad_version": kernel, "platform": platform.system(), "date": datetime.date.today().isoformat(),
          "library": {"name": "ElectricDriveDemoComponents", **library},
          "tests": {"passed": "--tests-passed" in sys.argv, "log": "runs/tests.log"}, "runs": runs,
          "models": [{"id": n, "component": f"InverterMotorDriveDemo.{'Surrogate' if n == 'DriveSurrogate' else 'Examples'}.{n}", "library": ".", "screenshots": []}
                     for n in ("MotorDrive", "SwitchingMotorDrive", "IGBTMotorDrive", "CurrentLoop", "SynchronousBuck", "RecoveryBench", "GateChargeBench", "DriveSurrogate", "SurrogateBench", "ProfileDrive")]}
old = json.loads((RUNS / "run_record.json").read_text()) if (RUNS / "run_record.json").exists() else {}
for m in record["models"]:
    m["screenshots"] = next((o["screenshots"] for o in old.get("models", []) if o["id"] == m["id"]), [])
(RUNS / "run_record.json").write_text(json.dumps(record, indent=1) + "\n")
sys.exit(0 if ok else 1)
