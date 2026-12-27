# InverterMotorDrive

A three-phase inverter drives a permanent-magnet motor under digital field-oriented control. The
bridge comes in three versions, and you swap them in one line: averaged, switching with silicon carbide
(SiC) MOSFETs, and switching with silicon IGBTs. The device data come from two public datasheets.

**Question:** which power device and switching frequency keep the torque ripple below 10 %, the
inverter loss below 200 W and the phase margin above 45 degrees?

![The drive](media/diagrams/MotorDrive.png)

## The swap

```dyad
component SwitchingMotorDrive
  extends MotorDrive(bridge = SiCBridge(f_sw = f_sw))
end
```

`MotorDrive` uses `AveragedBridge`, and `IGBTMotorDrive` uses `IGBTBridge`. Everything else is the same source: the motor, the
controller, the torque step and the data in `DriveData`.

## Results

400 V supply, 32 N·m at 3000 rpm (10 kW), 500 Hz current-loop bandwidth.

| Switching frequency | Ripple, SiC | Ripple, IGBT | Loss, SiC | Loss, IGBT | Phase margin |
|---|---|---|---|---|---|
| 10 kHz | 13.1 % | 13.3 % | 133 W | 228 W | 53° |
| 12 kHz | 10.9 % | 11.1 % | 135 W | 236 W | 58° |
| **16 kHz** | 8.3 % | 8.5 % | **139 W** | 254 W | 65° |
| 20 kHz | 6.8 % | 6.9 % | 143 W | 271 W | 68° |

**The device decides.** The SiC MOSFET meets all three limits at 16 and 20 kHz. The IGBT exceeds the loss
budget at every frequency. Its conduction loss alone is 184 W, so a lower frequency doesn't help: in the
Python check it still loses 207 W at 5 kHz, where the ripple is 27 %.

**The ripple sets the lowest frequency.** By the Python check, the SiC drive meets the ripple limit from about
13.25 kHz. The bandwidth stays at 500 Hz, so the margin only grows with frequency. You could spend it on
a faster loop.

**A hot device loses more.** With the datasheet values for 175 °C, the Python check gives 171 W for SiC and
331 W for the IGBT at 16 kHz. The answer stays the same. The SiC datasheet gives the switching energy at
25 °C only, so that value is unchanged.

## The two devices

Typical datasheet values at 25 °C. Both are 650 V parts in a 4-lead TO-247 package, but not a
matched pair. At 100 °C case temperature the MOSFET is rated for 70 A and the IGBT for 75 A. At 25 °C the ratings
are 99 A and 150 A.

| | SiC MOSFET | IGBT and its diode |
|---|---|---|
| Part | [onsemi NTH4L025N065SC1](https://www.onsemi.com/download/data-sheet/pdf/nth4l025n065sc1-d.pdf) | [onsemi FGH75T65SHDTL4](https://www.onsemi.com/download/data-sheet/pdf/fgh75t65shdtl4-d.pdf) |
| Conduction, forward | 19 mΩ | 1.04 V + 7.4 mΩ, a line through 1.34 V at 40 A and 1.60 V at 75 A |
| Conduction, reverse | 19 mΩ through the channel | The diode |
| Diode | 4.7 V, in the dead time only | 1.05 V + 10 mΩ, a line through 1.25 V at 20 A and 1.80 V at 75 A |
| Switching energy at 400 V | 177 µJ at 45 A | 2.62 mJ at 75 A |

The points at 40 A and 20 A are read from the curves in the datasheet. To use another device, copy
`SiCBridge` or `IGBTBridge` in `dyad/bridge.dyad` and enter its values.

- **Ripple** is the highest minus the lowest torque over the last electrical period, as a share of
  the mean torque, which is the rated torque of this example. The averaged bridge shows 0.02 % at 10 kHz.
- **Python check** is `scripts/reference.py`, which shares no code with the Dyad model and
  calculates each gate edge exactly. It agrees within 0.6 % on the ripple and 0.04 % on the loss.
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
| `DriveData` | Supply, motor and controller values, entered once |
| `FieldOrientedController` | Samples once per switching period: Clarke and Park transforms, d/q current control, inverse transforms, space-vector modulation |
| `AveragedBridge` | Phase voltage equals duty cycle times DC voltage, with the on-resistance of the SiC MOSFET |
| `SwitchingBridge` | Triangle carrier and three legs, each with two switches, their diodes and dead time |
| `SiCBridge`, `IGBTBridge` | The switching bridge with the data of a real device |
| `ThreePhasePMSM` | Motor with three phase terminals and an encoder |
| `CurrentLoop` | Continuous current loop for the phase margin |

The d/q current controller and the current reference come from `ElectricDriveComponents`.

## Run it

The package needs the `ElectricDriveComponents` library in a folder next to this one, at
`../ElectricDriveComponents`. Get it from https://github.com/DyadLang/ElectricDriveComponents. `f_sw` is in Hz.

```julia
using InverterMotorDrive
InverterMotorDrive.AveragedTransient()
InverterMotorDrive.SwitchingTransient(f_sw = 16e3)   # SiC MOSFETs
InverterMotorDrive.IGBTTransient(f_sw = 16e3)        # silicon IGBTs
include("scripts/margins.jl")
classical_margins(InverterMotorDrive.QLoopMargins(f_sw = 16e3).S)   # phase margin, gain margin, sensitivity peak
```

The first load compiles the package and takes several minutes. The switching model uses the
default solver settings. `test/runtests.jl` checks the results above and repeats three runs with much
tighter settings, which is the check on the solver. It also counts the gate edges. `scripts/save_runs.jl` saves the runs.

## Limits

- The switching energy is proportional to the current and the supply voltage. It comes from one datasheet point
  for each device, with the gate resistance and gate voltage of that test. For the IGBT, the straight line is about 15 %
  above the datasheet curve at 45 A. That is about 10 W at 16 kHz, and it doesn't change the answer.
- The SiC switching loss assumes the fast edges of the datasheet test, with a 2.2 Ω gate resistor. Motor drives often use
  slower edges to protect the motor insulation, and that costs switching energy. At 16 kHz the SiC drive stays
  below 200 W until the switching energy is 8.7 times higher, or 4.7 times with the on-resistance at 175 °C.
- The estimate is reported only. It isn't drawn from the DC supply.
- Saturation is not included. It lowers the inductance and raises the ripple, so use the inductance
  at rated current. In the Python check, 16 kHz stays below 10 % with a q-axis inductance 20 %
  lower (9.7 %) but not 30 % lower (10.9 %).
- Also not included: sloped switching edges and device capacitance as circuits (the datasheet energy covers their loss),
  EMC, sensor errors and the iron loss that the ripple causes.
- The results are for 32 N·m at 3000 rpm. `scripts/reference.py`, run at 1500, 3000, 4500 and
  5500 rpm, gave the highest ripple at 3000 rpm. The ripple in N·m falls little at part load, so it's a
  larger share of a smaller torque. Read the limit as 10 % of rated torque.
- The ripple is torque in the air gap at the switching frequency and above. The inertia of a real
  shaft filters most of it. It matters for peak current, extra motor loss and noise.
- There is no thermal model. The device values stay at 25 °C, whatever the loss is.
- The body diode of the MOSFET has a constant 4.7 V, its value at 45 A. The loss in the dead time is a little high at low current.
- The comparison doesn't include the price, the gate drive or the EMC effect of faster edges.
- The first milliseconds hold a start-up pulse of about 17 A, because the controller starts with zero
  current at full speed. The saved curves and the peak current start at 4.5 ms.
- The model hasn't been compared with a real drive.

## Slides

`deck/deck.html` opens in a browser and works offline. `deck/deck.pdf` is a copy. The curves and numbers
come from `runs/`.
