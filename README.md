# InverterMotorDriveDemo

<!-- story:start sources=71c89c1cc146 body=09c055a03a61 - generated from deck/deck.json; edit that and build the deck again -->
**Device and Switching Frequency Analysis of an Inverter Motor Drive.** System simulation of torque ripple, inverter loss and control margin at 10 kW.

## Problem

Insulated-gate bipolar transistors (IGBTs) in the inverter lose energy in conduction and switching. At 16 kHz, this inverter loss is 254 W. A lower frequency decreases the loss but increases the torque ripple.

**Requirement:** At 32 N·m and 3000 rpm, the example limits are 10 % torque ripple, 200 W inverter loss and 45° phase margin.

## Model

A 400 V supply, a three-phase bridge, a permanent-magnet motor and a current controller. The bridge model gives the average voltages.

![The motor drive with the averaged bridge](media/diagrams/MotorDrive.png)

## Result

**At 32 N·m and 3000 rpm, the SiC MOSFET at 16 kHz meets the ripple, loss and margin limits.**

![Inverter loss against time](media/readme-result.svg)

| Result | Value |
|---|---|
| Torque ripple. The limit is 10 % | 8.3 % |
| Inverter loss. The limit is 200 W | 139 W |
| Phase margin. The limit is 45° | 65° |

The power device has the larger effect on the loss. The switching frequency sets the ripple. The SiC MOSFET also meets the example limits at 20 kHz. With the IGBT, the inverter loss is 228 W or more at the four frequencies. The two results use typical datasheet values at 25 °C.

**Limits:** No measured data for this drive. With 175 °C conduction data, the SiC loss at 16 kHz is 171 W. Slower switching edges increase the loss.

**Technical notes:** [`docs/notes.md`](docs/notes.md) discusses the model, the decisions behind it and what we learned.
<!-- story:end -->

## Other examples

- **Buck converter at device level.** A 48 V to 12 V converter with a detailed MOSFET model. It shows the
  effect of the dead time on the loss and on the current peak. See the [deck](deck/buck/deck.pdf).
- **Surrogate of the drive.** A fast substitute for the switching drive in system studies, about 200 times
  faster. See the [deck](deck/surrogate/deck.pdf).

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

## Files

- [`docs/notes.md`](docs/notes.md): technical discussion and next steps
- [`docs/reference.md`](docs/reference.md): detailed results, device data, limits and model parts
- `deck/deck.html`, `deck/buck/deck.html`, `deck/surrogate/deck.html`: interactive slides. Download a file and
  open it in a browser. A PDF copy is next to each one
- [`runs/run_record.json`](runs/run_record.json): saved runs behind each number
