# InverterMotorDrive

An inverter and a permanent magnet motor in Dyad, with an averaged bridge and a switching (PWM) bridge.
You design the current control on the averaged bridge, then change one line to see the torque ripple
and the inverter loss, and choose a switching frequency.

![The drive](media/diagrams/MotorDrive.png)

| Folder or file | Contents |
|---|---|
| [`InverterMotorDrive/`](InverterMotorDrive/README.md) | The Dyad library, its tests and scripts. Start with its README. |
| `by-hand.md` | Steps from a blank model to the result |
| `deck/` | Slides (`deck.html` works offline) and a PDF copy |
| `talk-track.md` | What to say with the slides |
| `runs/` | Saved curves and numbers behind the slides |
| `demo.json` | The plan and the acceptance criteria, which `acceptance.lock` fixes |

## Get started

The library needs `ElectricDriveComponents`, which is private. Clone both repositories into the same folder:

```
some-folder/
  ElectricDriveComponents/
  InverterMotorDrive/          this repository
    InverterMotorDrive/        the Dyad library: open this folder in Dyad Studio
```

The device data and the limits are examples. There is no comparison with hardware, and the motor has no
saturation. The library README lists what else the model leaves out.
