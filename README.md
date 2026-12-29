# InverterMotorDriveDemo

<!-- story:start sources=8cff8a897118 body=95d0bde3d483 - generated from deck/deck.json; edit that and build the deck again -->
**Device and Switching Frequency Analysis of an Inverter Motor Drive.** System simulation of torque ripple, inverter loss and control margin at 10 kW.

## Problem

Silicon IGBTs lose energy during conduction and at each switching event. At 16 kHz, the inverter loss of a 10 kW motor drive is then 254 W. A lower switching frequency decreases the loss, but it increases the torque ripple.

`Δi ∝ V_dc / (L f_sw),  P_sw ∝ f_sw E_sw`

Ripple current Δi, supply voltage V_dc, motor inductance L, switching frequency f_sw, switching loss P_sw and switching energy E_sw.

**Significance**

- **Ripple increases the motor loss.** Ripple current also increases the peak current and the acoustic noise.
- **Inverter loss sets the cooling.** The heat sink must remove the conduction loss and the switching loss.
- **Control delay decreases the phase margin.** A digital controller has a delay in proportion to the switching period.

**Requirement:** At 32 N·m and 3000 rpm, the example limits are 10 % torque ripple, 200 W inverter loss and 45° phase margin.

## Model and analyses

**Averaged bridge.** A 400 V supply, a three-phase bridge, a permanent-magnet motor and a current controller. The bridge model gives the average voltages.

![The motor drive with the averaged bridge](media/diagrams/MotorDrive.png)

**SiC bridge.** The same motor drive with pulse-width modulation (PWM) and six silicon carbide (SiC) MOSFETs, type NTH4L025N065SC1.

![The motor drive with the SiC bridge](media/diagrams/SwitchingMotorDrive.png)

**IGBT bridge.** The same motor drive with six silicon IGBTs and their diodes, type FGH75T65SHDTL4.

![The motor drive with the IGBT bridge](media/diagrams/IGBTMotorDrive.png)

**Current loop.** A continuous model of the current loop for linear analysis. The motor and controller data are the same.

![The continuous current loop](media/diagrams/CurrentLoop.png)

1. **Averaged and switching models:** Torque step to 32 N·m at 3000 rpm and 10 kHz.
2. **Comparison of two power devices:** Ripple and loss at 10, 12, 16 and 20 kHz, with data from public datasheets.
3. **Phase margin:** Linear analysis of the current loop at each frequency.

## Live demonstration

Paste this request into the Dyad Agent:

> In InverterMotorDriveDemo, replace IGBTBridge with SiCBridge in IGBTMotorDrive. Compile the model and run IGBTMotorDriveTransient with f_sw = 16e3. Report the mean inverter loss and the torque ripple from 20 ms to 25 ms.

**Before.** With the IGBT, the mean loss exceeds the 200 W example limit.

**After.** With the SiC MOSFET, the mean loss meets the limit. The ripple is almost the same.

## Verification

Source of the device data and limits of the analysis.

| Result | Value |
|---|---|
| SiC MOSFET on-resistance, datasheet | 19 mΩ |
| IGBT voltage at 75 A, datasheet | 1.60 V |

**Reference:** Public datasheets of the two devices, with typical values at 25 °C. The motor data are example values.

**Limits:** No measured data for this drive. With 175 °C conduction data, the SiC loss at 16 kHz is 171 W. Slower switching edges increase the loss.

## Conclusion

**At 32 N·m and 3000 rpm, the SiC MOSFET at 16 kHz meets the ripple, loss and margin limits.**

| Result | Value |
|---|---|
| Torque ripple. The limit is 10 % | 8.3 % |
| Inverter loss. The limit is 200 W | 139 W |
| Phase margin. The limit is 45° | 65° |

The power device has the larger effect on the loss. The switching frequency sets the ripple. The SiC MOSFET also meets the example limits at 20 kHz. With the IGBT, the inverter loss is 228 W or more at the four frequencies. The two results use typical datasheet values at 25 °C.
<!-- story:end -->

## The swap

```dyad
example component SwitchingMotorDrive
  extends MotorDrive(bridge = InverterMotorDriveDemo.Components.SiCBridge(f_sw = f_sw))
end
```

`MotorDrive` uses `AveragedBridge`, and `IGBTMotorDrive` uses `IGBTBridge`. Everything else
is the same source: the motor, the controller, the torque step and the data in
`PartialDriveData`.

## Detailed results

400 V supply, 32 N·m at 3000 rpm (10 kW), 500 Hz current-loop bandwidth.

| Switching frequency | Ripple, SiC | Ripple, IGBT | Loss, SiC | Loss, IGBT | Phase margin |
|---|---|---|---|---|---|
| 10 kHz | 13.1 % | 13.3 % | 133 W | 228 W | 53° |
| 12 kHz | 10.9 % | 11.1 % | 135 W | 236 W | 58° |
| **16 kHz** | 8.3 % | 8.5 % | **139 W** | 254 W | 65° |
| 20 kHz | 6.8 % | 6.9 % | 143 W | 271 W | 68° |

**A lower frequency doesn't help the IGBT.** Its conduction loss alone is 184 W: it still
loses 207 W at 5 kHz, where the ripple is 27 %.

**The ripple sets the lowest frequency.** The SiC drive meets the ripple limit at 13.2 kHz,
with 9.9 %. The bandwidth stays at 500 Hz, so the margin only grows with frequency. You
could spend it on a faster loop.

**A hot device loses more.** With the datasheet values for 175 °C, the loss at 16 kHz is 171
W for SiC and 331 W for the IGBT. The answer stays the same. The SiC datasheet gives the
switching energy at 25 °C only, so that value is unchanged.

## The two devices

Typical datasheet values at 25 °C. Both are 650 V parts in a 4-lead TO-247 package, but not
a matched pair. At 100 °C case temperature the MOSFET is rated for 70 A and the IGBT for 75
A. At 25 °C the ratings are 99 A and 150 A.

| | SiC MOSFET | IGBT and its diode |
|---|---|---|
| Part | [onsemi NTH4L025N065SC1](https://www.onsemi.com/download/data-sheet/pdf/nth4l025n065sc1-d.pdf) | [onsemi FGH75T65SHDTL4](https://www.onsemi.com/download/data-sheet/pdf/fgh75t65shdtl4-d.pdf) |
| Conduction, forward | 19 mΩ | 1.04 V + 7.4 mΩ, a line through 1.34 V at 40 A and 1.60 V at 75 A |
| Conduction, reverse | 19 mΩ through the channel | The diode |
| Diode | 4.7 V, in the dead time only | 1.05 V + 10 mΩ, a line through 1.25 V at 20 A and 1.80 V at 75 A |
| Switching energy at 400 V | 177 µJ at 45 A | 2.62 mJ at 75 A |

The points at 40 A and 20 A are read from the curves in the datasheet. To use another
device, copy `SiCBridge` or `IGBTBridge` in `dyad/Components` and enter its values.

- **Ripple** is the highest minus the lowest torque over the last electrical period, as a
  share of the mean torque, which is the rated torque of this example. The averaged bridge
  shows 0.02 % at 10 kHz.
- **Loss** is conduction plus an estimate of the switching loss.
- **Phase margin** comes from `CurrentLoop`. A clocked controller can't be linearized
  directly, so this model uses the continuous form of the same controller, with a delay of
  1.5 samples. It shares the data in `PartialDriveData`, but it has its own motor part,
  `PMSM` in d/q. If you add an effect to one motor, add it to the other. A test compares the
  two on a torque step. The table shows the classical margin of the q-axis loop, the smaller
  of the two. The report of the analysis prints a lower bound from the sensitivity peak
  instead, 43.8° at 16 kHz.

The 10 % ripple limit and the 200 W loss budget are choices for this example, not standards.
The ripple limit was chosen after the first run at 10 kHz.

## What is inside

| Part | Purpose |
|---|---|
| `PartialDriveData` | Supply, motor and controller values, entered once |
| `FieldOrientedController` | Samples once per switching period: Clarke and Park transforms, d/q current control, inverse transforms, space-vector modulation |
| `AveragedBridge` | Phase voltage equals duty cycle times DC voltage, with the on-resistance of the SiC MOSFET |
| `SwitchingBridge` | Triangle carrier and three legs, each with two switches, their diodes and dead time |
| `SiCBridge`, `IGBTBridge` | The switching bridge with the data of a real device |
| `ThreePhasePMSM` | Motor with three phase terminals and an encoder |
| `CurrentLoop` | Continuous current loop for the phase margin |

The d/q current controller and the current reference come from `ElectricDriveDemoComponents`.

## Buck converter at device level

![The buck converter](media/diagrams/SynchronousBuck.png)

`SynchronousBuck` converts 48 V to 12 V at 200 kHz. Here the switches are not ideal:
`PowerMOSFET` has the channel, the voltage-dependent capacitances, the gate resistance and a
body diode with reverse recovery. Its data come from the public datasheet of the 100 V
[onsemi NTMFS4D2N10MD](https://www.onsemi.com/download/data-sheet/pdf/ntmfs4d2n10md-d.pdf).

`SynchronousBuckTransient` starts with an empty output capacitor, follows a 1 ms soft start
and gets a load step from 5 A to 10 A. It runs with the default solver and tolerances. It
takes about 920,000 steps with the rejected ones, so the analysis raises the default limit
of one million steps.

| Result | Buck converter | Limit |
|---|---|---|
| Largest error of the output during the load step | 2.8 % | 5 % |
| Error at the end, with the ripple | 0.17 % | 1 % |
| Highest output during the soft start | 12.01 V | |
| Loss at 10 A | 2.5 W with the gate drive, 97.9 % efficiency | |
| Heat of all parts against the net input power | equal within 0.05 % of the loss | 0.1 % |

**Dead time.** `SynchronousBuckTransient(t_dead = 10e-9)` changes the dead time. The voltage
results above stay the same for all six settings, and the loss at 10 A changes:

| Dead time | Loss at 10 A | Loss at 5 A | Peak current of the upper MOSFET at turn-on |
|---|---|---|---|
| 0 ns | 9.7 W | 9.1 W | 121 A |
| 5 ns | 2.7 W | 2.0 W | 40 A |
| **10 ns** | **2.1 W** | 1.3 W | 39 A |
| 20 ns | 2.4 W | 1.3 W | 45 A |
| 40 ns (default) | 2.5 W | 1.3 W | 48 A |
| 100 ns | 2.7 W | 1.4 W | 48 A |

At 0 and 5 ns both MOSFETs conduct at the same time. Above 10 ns the body diode conducts for
longer. The gate drivers here have no timing error. A real one does, so 20 ns is the safer
choice.

**Comparison with data.** The MOSFET is fitted to the datasheet curves, and these results
are compared with its tables:

| | Model | Datasheet, typical |
|---|---|---|
| On-resistance at 10 V gate voltage | 3.85 mΩ | 3.8 mΩ |
| Gate charge to 10 V, at 50 V and 46 A | 38.6 nC | 40 nC |
| Plateau voltage at 46 A | 5.3 V | 5.0 V |
| Reverse recovery charge, 23 A at 1000 A/µs | 186 nC | 196 nC |
| Reverse recovery time, same test | 22.5 ns | 23.1 ns |

The two diode time constants were chosen with the recovery test at 1000 A/µs, so those two
rows show the fit. At 100 A/µs the model gives about 120 nC and the datasheet 66 nC. The
datasheet doesn't give the test voltage; 50 V is assumed here. There is no measured
converter to compare with.

**Limits.** No package or board inductance, so there is no ringing and the voltage never
passes 48 V. A real circuit needs a voltage margin. In the converter the current slope
reaches more than 20,000 A/µs, far above the 1000 A/µs of the recovery test. The reverse
recovery costs about 0.56 W of the 2.5 W, half of it in the channels, and this part is an
extrapolation. With inductance the slope would be lower, and this model can't say how the
loss would change. No core loss and no temperature. The controller, inductor and capacitor
are example values.

## Surrogate of the drive

![The surrogate](media/diagrams/DriveSurrogate.png)

`DriveSurrogate` replaces the SiC bridge, the motor and the controller at 16 kHz. Its inputs
are the torque request and the speed. Its outputs are the torque, the inverter loss and the
three phase currents, as the mean of each switching period.

The architecture is as simple as the target allows: a polynomial for the reference currents,
one linear step per switching period with 24 coefficients, and small formulas for torque and
loss. The linear step uses the last two currents and references, the integral of the current
error, and the signs of the three phase currents. The signs stand for the diode voltage in
the dead time. Least squares gives the first fit. A few Gauss-Newton steps then reduce the
error of the surrogate when it runs on its own output. The whole fit takes less than a
minute.

The fit uses 24 runs of the switching drive with random torque levels and speed ramps. The
check uses 8 other runs.

| Check on the 8 other runs | Result | Target |
|---|---|---|
| RMS error of the phase currents, relative to their RMS value at 32 N·m | 1.14 % | 2 % |
| Same, worst single run | 2.1 % | |
| Largest error at the start of a run | 22 % | |
| Largest error after the first 5 ms | 12 % | |
| Torque error, RMS | 0.30 N·m | |
| Loss energy of a run, worst case | 0.9 % | |
| Solve time against the switching drive | about 200 times faster | 100 times |
| Solve time against the averaged drive | about 4 times faster | |

**Limits.** The 2 % holds for the check runs together. One of the 8 has 2.1 %. Every run
holds each torque level for 5 ms, so faster changes are not checked. The surrogate holds for
this motor, controller, 400 V supply, 16 kHz, 25 °C, -40 to 40 N·m and 0 to 3000 rpm. It has
no switching ripple. The largest errors occur in the first periods of a run, because the
motor already turns and the controller hasn't applied a voltage yet. The averaged drive is
also fast and stays valid when you change a parameter, so use the surrogate when speed
matters or when you don't want to share the design. There is no FMU of the surrogate yet.

A torque request above 40 N·m is limited to 40 N·m.

To fit it again, for example after a change of the motor:

```bash
julia +dyad-3.6.0 --project=. scripts/surrogate_data.jl    # 32 runs of the switching drive, about ten minutes
julia +dyad-3.6.0 --project=. scripts/fit_surrogate.jl     # writes the fitted coefficients
dyad compile .
julia +dyad-3.6.0 --project=. scripts/save_surrogate.jl    # the table above
```

`scripts/save_surrogate_profiles.jl` runs both models on one more profile, which is in
neither the fit nor the check. The current error is 0.7 %, and the solve takes 15 ms instead
of 2.6 s: 170 times faster in this measurement.

## Simulation speed

`scripts/speed.jl` measures the shortest of three repeated runs in one session, on a shared
Linux server.

| Model | Simulated time | Accepted steps | Solve time | Solve time per simulated ms | Whole analysis |
|---|---|---|---|---|---|
| Averaged bridge, 10 kHz | 25 ms | 2,962 | 0.02 s | 0.9 ms | 12 s |
| Switching bridge, SiC, 10 kHz | 25 ms | 79,979 | 1.01 s | 40 ms | 13 s |
| Switching bridge, SiC, 20 kHz | 25 ms | 112,488 | 1.72 s | 69 ms | 14 s |
| Buck converter at device level, 200 kHz | 2 ms | 835,291 | 17.11 s | 8,556 ms | 18 s |

The solve uses the solver and tolerances of the analysis. For the drives, most of a repeated
analysis is the time to build the model. For the buck converter, nearly all of it is the
solve. The first run in a session also compiles the simulation code. That adds up to 40 s
here.

## Run it

You need Dyad 3.6.0. `Pkg.instantiate()` installs the libraries, including
[ElectricDriveDemoComponents](https://github.com/DyadLang/ElectricDriveDemoComponents),
from the JuliaHub package server. `f_sw` is in Hz.

```julia
using InverterMotorDriveDemo.Examples
MotorDriveTransient()
SwitchingMotorDriveTransient(f_sw = 16e3)   # SiC MOSFETs
IGBTMotorDriveTransient(f_sw = 16e3)        # silicon IGBTs
SynchronousBuckTransient()                  # buck converter at device level
SurrogateBenchTransient()                   # surrogate of the drive
include("scripts/margins.jl")
# Phase margin, gain margin and sensitivity peak
classical_margins(CurrentLoopQAxisMargins(f_sw = 16e3).S)
```

The first load compiles the package and takes several minutes. The switching analyses use
the default solver and tolerances, with a step limit of 0.5 µs. Without it, the solver can
step over a whole pulse at low speed. Keep the limit in your own analyses of a switching
bridge. `test/runtests.jl` checks the results above and repeats three runs with much tighter
settings, which is the check on the solver. It also counts the gate edges. The environment
variable `GROUP` selects one group of tests. `scripts/save_runs.jl` saves the runs.

## Limits

- The switching energy is proportional to the current and the supply voltage. It comes from
  one datasheet point for each device, with the gate resistance and gate voltage of that
  test. For the IGBT, the straight line is about 15 % above the datasheet curve at 45 A.
  That is about 10 W at 16 kHz, and it doesn't change the answer.
- The SiC switching loss assumes the fast edges of the datasheet test, with a 2.2 Ω gate
  resistor. Motor drives often use slower edges to protect the motor insulation, and that
  costs switching energy. At 16 kHz the SiC drive stays below 200 W until the switching
  energy is 8.7 times higher, or 4.7 times with the on-resistance at 175 °C.
- The estimate is reported only. It isn't drawn from the DC supply.
- Saturation is not included. It lowers the inductance and raises the ripple, so use the
  inductance at rated current. 16 kHz stays below 10 % with a q-axis inductance 20 % lower
  (9.7 %) but not 30 % lower (10.8 %).
- Also not included: sloped switching edges and device capacitance as circuits (the
  datasheet energy covers their loss), EMC, sensor errors and the iron loss that the ripple
  causes.
- The results are for 32 N·m at 3000 rpm. Runs at 1500, 3000, 4500 and 5500 rpm gave the
  highest ripple at 3000 rpm. `scripts/save_variants.jl` saves these runs. The ripple in N·m
  falls little at part load, so it's a larger share of a smaller torque. Read the limit as
  10 % of rated torque.
- The ripple is torque in the air gap at the switching frequency and above. The inertia of a
  real shaft filters most of it. It matters for peak current, extra motor loss and noise.
- There is no thermal model. The device values stay at 25 °C, whatever the loss is.
- The body diode of the MOSFET has a constant 4.7 V, its value at 45 A. The loss in the dead
  time is a little high at low current.
- The comparison doesn't include the price, the gate drive or the EMC effect of faster
  edges.
- The first milliseconds hold a start-up pulse of about 17 A, because the controller starts
  with zero current at full speed. The saved curves and the peak current start at 4.5 ms.

## Slides

| Deck | Subject |
|---|---|
| `deck/deck.html` | Power device and switching frequency of the inverter |
| `deck/buck/deck.html` | Dead time and loss of the buck converter |
| `deck/surrogate/deck.html` | Surrogate of the drive for system studies |

Each one opens in a browser and works offline, with a PDF copy next to it. The curves and
numbers come from `runs/`.
