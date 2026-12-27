# InverterMotorDrive

A three-phase inverter drives a permanent-magnet motor under digital field-oriented control. The
bridge comes in two versions, averaged and switching, and you swap them in one line.

**Question:** which switching frequency keeps the torque ripple below 10 %, the inverter loss
below 200 W and the phase margin above 45 degrees?

![The drive](media/diagrams/MotorDrive.png)

## The swap

```dyad
component SwitchingMotorDrive
  extends MotorDrive(bridge = SwitchingBridge(f_sw = f_sw, R_on = R_on, E_sw = E_sw))
end
```

`MotorDrive` uses `AveragedBridge`. Everything else is the same source: the motor, the
controller, the torque step and the data in `DriveData`.

## Results

400 V supply, 32 N·m at 3000 rpm (10 kW), 500 Hz current-loop bandwidth.

| Switching frequency | Torque ripple | Python check | Inverter loss | Phase margin |
|---|---|---|---|---|
| 10 kHz | 13.1 % | 13.1 % | 169 W | 53° |
| 12 kHz | 10.8 % | 10.8 % | 176 W | 58° |
| **16 kHz** | 8.3 % | 8.4 % | 191 W | 65° |
| 20 kHz | 6.8 % | 6.8 % | 206 W | 68° |

16 kHz is the only one of these four settings that meets all three limits, for this example device
and operating point. The phase margin is met at every setting, so ripple and loss decide. The
bandwidth stays at 500 Hz, so the margin only grows with frequency. You could spend it on a faster loop.

**The choice depends on the device.** Of these four settings, 16 kHz stays the only answer for a
switching energy from 27.4 to 34.4 µJ per ampere, or for an on-resistance from 19.0 to 21.3 mΩ. Below
these ranges, which a fast silicon-carbide MOSFET can reach, 20 kHz also fits the budget. Above them,
none of these four settings meets both limits.

**16 kHz isn't a sharp optimum.** By the Python check and the loss formula, any frequency from about
13.5 to 18 kHz meets all three limits. 16 kHz is the setting in that window that was simulated.

- **Ripple** is the highest minus the lowest torque over the last electrical period, as a share of
  the mean torque, which is the rated torque of this example. The averaged bridge shows 0.02 % at 10 kHz.
- **Python check** is `scripts/reference.py`, which shares no code with the Dyad model and
  calculates each gate edge exactly.
- **Loss** is conduction plus an estimate of the switching loss.
- **Phase margin** comes from `CurrentLoop`. A clocked controller can't be linearized directly, so
  this model uses the continuous form of the same controller, with a delay of 1.5 samples. It
  shares the data in `DriveData`, but it has its own motor part, `PMSM` in d/q. If you add an
  effect to one motor, add it to the other. A test compares the two on a torque step. The
  table shows the classical margin of the q-axis loop, the smaller of the two. The report of the
  analysis prints a lower bound from the sensitivity peak instead, 43.8° at 16 kHz.

The 10 % ripple limit and the 200 W loss budget are choices for this example, not standards. The
ripple limit was chosen after the first run at 10 kHz.

## What is inside

| Part | Purpose |
|---|---|
| `DriveData` | Supply, motor, controller and main device values, entered once. The dead time, the diode voltage and the voltage at which `E_sw` holds are defaults of the bridges |
| `FieldOrientedController` | Samples once per switching period: Clarke and Park transforms, d/q current control, inverse transforms, space-vector modulation |
| `AveragedBridge` | Phase voltage equals duty cycle times DC voltage |
| `SwitchingBridge` | Triangle carrier and three legs, each with two MOSFETs, body diodes and dead time |
| `ThreePhasePMSM` | Motor with three phase terminals and an encoder |
| `CurrentLoop` | Continuous current loop for the phase margin |

The d/q current controller and the current reference come from `ElectricDriveComponents`.

## Run it

The package needs the `ElectricDriveComponents` library in a folder next to this one, at
`../ElectricDriveComponents`. That library is not public yet. `f_sw` is in Hz.

```julia
using InverterMotorDrive
InverterMotorDrive.AveragedTransient()
InverterMotorDrive.SwitchingTransient(f_sw = 16e3)
include("scripts/margins.jl")
classical_margins(InverterMotorDrive.QLoopMargins(f_sw = 16e3).S)   # phase margin, gain margin, sensitivity peak
```

The first load compiles the package and takes several minutes. The switching model uses the
default solver settings. `test/runtests.jl` checks the results above and repeats two runs with much
tighter settings, which is the check on the solver. It also counts the gate edges. `scripts/save_runs.jl` saves the runs.

## Limits

- The switching loss is an estimate from an assumed 30 µJ per ampere at 400 V. Set `E_sw`
  in `DriveData` from your datasheet before you choose a device.
- The estimate is reported only. It isn't drawn from the DC supply.
- Saturation is not included. It lowers the inductance and raises the ripple, so use the inductance
  at rated current. In the Python check, 16 kHz stays below 10 % with a q-axis inductance 20 %
  lower (9.7 %) but not 30 % lower (10.8 %).
- Also not included: sloped switching edges, diode recovery, device capacitance,
  EMC, sensor errors and the iron loss that the ripple causes.
- The results are for 32 N·m at 3000 rpm. `scripts/reference.py`, run at 1500, 3000, 4500 and
  5500 rpm, gave the highest ripple at 3000 rpm. The ripple in N·m falls little at part load, so it's a
  larger share of a smaller torque. Read the limit as 10 % of rated torque.
- The ripple is torque in the air gap at the switching frequency and above. The inertia of a real
  shaft filters most of it. It matters for peak current, extra motor loss and noise.
- The on-resistance of 20 mΩ is the value at operating temperature, not at 25 °C.
- The first milliseconds hold a start-up pulse of about 17 A, because the controller starts with zero
  current at full speed. The saved curves and the peak current start at 4.5 ms.
- The model hasn't been compared with a real drive.

## Slides

`deck/deck.html` opens in a browser and works offline. `deck/deck.pdf` is a copy. The curves and numbers
come from `runs/`.
