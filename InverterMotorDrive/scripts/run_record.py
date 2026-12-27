"""Collects ../runs/*.metrics.json in ../runs/run_record.json and checks the acceptance numbers.

    python3 scripts/run_record.py MODEL_HASHES.json [--tests-passed]

MODEL_HASHES.json maps each model name to its hash. Run every case of scripts/save_runs.jl first.
"""
import datetime, json, operator, pathlib, platform, re, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
DEMO, RUNS = HERE.parent.parent, HERE.parent.parent / "runs"
OPS = {"<": operator.lt, "<=": operator.le, ">": operator.gt, ">=": operator.ge, "==": operator.eq}
hashes = json.loads(pathlib.Path(sys.argv[1]).read_text())
if not all(re.fullmatch("[0-9a-f]{16,64}", h) for h in hashes.values()):
    sys.exit("The first argument must be a file with one hash per model")

sys.path.insert(0, str(HERE))
import reference

load = lambda n: json.loads((RUNS / f"{n}.metrics.json").read_text())
value = lambda r, k: r["metrics"][k]["value"]
runs = []
for n in ["averaged_10k", "switching_10k", "switching_12k", "switching_16k", "switching_20k", "loop_10k", "margins"]:
    r = load(n)
    r["model"] = r.pop("component").split(".")[-1]
    r["model_hash"] = hashes[r["model"]]
    if (RUNS / f"{n}.csv").exists():
        r["csv"] = f"{n}.csv"
    runs.append(r)
by_id = {r["id"]: r for r in runs}

averaged, switching = by_id["averaged_10k"], by_id["switching_10k"]
difference = 100 * abs(value(switching, "mean_torque") / value(averaged, "mean_torque") - 1)
runs.append({"id": "comparison", "model": "SwitchingMotorDrive", "model_hash": hashes["SwitchingMotorDrive"], "csv": "switching_10k.csv",
             "inputs": {"f_sw": 10e3}, "metrics": {"mean_torque_difference_percent": {"value": difference, "unit": "%"},
             "step_peak_difference": {"value": abs(value(by_id["loop_10k"], "peak_i_q_sampled") - value(by_id["loop_10k"], "peak_i_q_continuous")), "unit": "A"}}})
for k in (10, 12, 16, 20):
    ref = reference.simulate(k * 1e3)
    ripple = value(by_id[f"switching_{k}k"], "torque_ripple")
    runs.append({"id": f"reference_{k}k", "kind": "reference", "source": "scripts/reference.py", "inputs": {"f_sw": k * 1e3}, "metrics": {
        "torque_ripple": {"value": ref["torque_ripple"], "unit": "N m"}, "mean_torque": {"value": ref["mean_torque"], "unit": "N m"},
        "ripple_difference_percent": {"value": 100 * abs(ripple / ref["torque_ripple"] - 1), "unit": "%"}}})
by_id = {r["id"]: r for r in runs}

# One table for the frequency decision. It also holds the runs that have no curve of their own
table = [[k, value(by_id[f"switching_{k}k"], "torque_ripple_percent"),
          100 * value(by_id[f"reference_{k}k"], "torque_ripple") / value(by_id[f"reference_{k}k"], "mean_torque"),
          value(by_id[f"switching_{k}k"], "conduction_loss"), value(by_id[f"switching_{k}k"], "inverter_loss"),
          value(by_id["margins"], f"phase_margin_{k}k")] for k in (10, 12, 16, 20)]
with open(RUNS / "frequency.csv", "w") as f:
    print("f_khz,ripple_percent,reference_ripple_percent,conduction_loss_w,inverter_loss_w,phase_margin_deg", file=f)
    for row in table:
        print(*(round(v, 4) for v in row), sep=",", file=f)
worst = max(value(by_id[f"reference_{k}k"], "ripple_difference_percent") for k in (10, 12, 16, 20))
runs.append({"id": "frequency", "model": "SwitchingMotorDrive", "model_hash": hashes["SwitchingMotorDrive"], "csv": "frequency.csv",
             "inputs": {"f_sw": [10e3, 12e3, 16e3, 20e3]}, "metrics": {"worst_ripple_difference_percent": {"value": worst, "unit": "%"},
                         # Switching energies between which 16 kHz is within the loss budget and 20 kHz isn't
                         "e_sw_low": {"value": 30 * (200 - table[3][3]) / (table[3][4] - table[3][3]), "unit": "uJ/A"},
                         "e_sw_high": {"value": 30 * (200 - table[2][3]) / (table[2][4] - table[2][3]), "unit": "uJ/A"}}})
for r in runs:
    r.setdefault("csv", "frequency.csv")
# A close look at the ripple: the first 2 ms of the last electrical period
for n in ["averaged_10k"] + [f"switching_{k}k" for k in (10, 12, 16, 20)]:
    lines = (RUNS / f"{n}_steady.csv").read_text().splitlines()
    (RUNS / f"{n}_close.csv").write_text("\n".join([lines[0]] + [l for l in lines[1:] if float(l.split(",")[0]) <= 22]) + "\n")
    runs.append({**by_id[n], "id": f"{n}_close", "csv": f"{n}_close.csv"})
by_id = {r["id"]: r for r in runs}

ok = True
for a in json.loads((DEMO / "demo.json").read_text())["acceptance"]:
    v = value(by_id[a["run"]], a["metric"])
    met = OPS[a["op"]](v, a["value"])
    ok &= met
    print("met    " if met else "NOT MET", a["run"], a["metric"], round(v, 4), a["op"], a["value"])
library = HERE.parent.parent.parent / "ElectricDriveComponents"
git = lambda *a: subprocess.run(["git", "-C", str(library), *a], capture_output=True, text=True, check=True).stdout.strip()
kernel = re.search(r'kernel = "(.*?)"', (HERE.parent / "Project.toml").read_text())[1]
record = {"dyad_version": kernel, "platform": platform.system(), "date": datetime.date.today().isoformat(),
          "library_commit": git("rev-parse", "HEAD"), "library_clean": not git("status", "--porcelain"),
          "tests": {"passed": "--tests-passed" in sys.argv, "log": "runs/tests.log"}, "runs": runs,
          "models": [{"id": n, "component": f"InverterMotorDrive.{n}", "library": "InverterMotorDrive", "screenshots": []}
                     for n in ("MotorDrive", "SwitchingMotorDrive", "CurrentLoop")]}
old = json.loads((RUNS / "run_record.json").read_text()) if (RUNS / "run_record.json").exists() else {}
for m in record["models"]:
    m["screenshots"] = next((o["screenshots"] for o in old.get("models", []) if o["id"] == m["id"]), [])
(RUNS / "run_record.json").write_text(json.dumps(record, indent=1) + "\n")
sys.exit(0 if ok else 1)
