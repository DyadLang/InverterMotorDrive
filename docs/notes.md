# Technical notes: power device, switching frequency and loss of a motor inverter

The numbers come from the saved runs in `runs/`, unless the text names another source. Run names are in `code style`. The operating point is 32 N·m at 3000 rpm with a 400 V supply.

## Why the inverter loss is the critical variable

Three limits apply: 10 % torque ripple, 200 W inverter loss and 45° phase margin. They are example values. We set the loss limit before we calculated a loss, and the ripple limit after the first run at 10 kHz.

The current ripple is proportional to `V_dc / (L f_sw)`, so it decreases when the switching frequency f_sw increases. The switching loss increases with f_sw. We expected a compromise between the two. The results show something else. The IGBT has a conduction loss of 184 W, almost independent of the frequency. Its loss is 254 W at 16 kHz and still 207 W at 5 kHz, where the ripple is 27 % (`igbt_5k`). The loss falls below 200 W only under about 3.3 kHz, by extrapolation, where the ripple is about 40 %. So no frequency meets both limits. The device has the larger effect on the loss, and the frequency decides the ripple.

The phase margin is above 45° at all four frequencies. It increases with frequency, because the bandwidth stays at 500 Hz and the control delay becomes shorter.

## Model decisions

- **Ideal switches with a loss calculation.** The bridge switches in the simulation, but its edges have no slope. The switching energy comes from the datasheet and is proportional to current and voltage. This is much faster than a device model, and the ripple does not need more detail.
- **Diodes and dead time are in the bridge.** During the dead time, the current flows through the diodes, and this changes both the voltage and the loss.
- **A second model for the phase margin.** The second model is a continuous equivalent of the sampled controller, with a delay of 1.5 sampling periods. The peak current of the two models agrees within 0.5 A, but during the torque step the difference is up to 12 A. Use the margin as a design value, not as a prediction of the step.

The first version used generic device data. The answer then depended on small changes of the assumed switching energy. Two real datasheets removed this problem, but the two devices are not a matched pair. A larger IGBT can change the result.

## Numerical detail

- **The solver can step over a pulse.** A variable-step solver sees constant inputs between two edges and increases its step. At low speed, it then missed complete pulses. A step limit of 0.5 µs prevents this. The tests also count the gate edges: 960 of 960 in `igbt_16k`.
- **Average over complete periods.** Ripple and loss use complete electrical periods. The instantaneous loss has a short pulse in each dead time. A plot of it is difficult to read, so the curves show an average over two switching periods.
- **Start-up.** The controller starts with zero current at full speed. This gives a pulse of about 17 A in the first milliseconds, which is not part of the result. The evaluation starts at 4.5 ms.

## Buck converter: the dead time has an optimum

The buck converter uses a detailed MOSFET with voltage-dependent capacitances and diode recovery. With no dead time, both MOSFETs conduct and the current peak is 121 A. The loss at 10 A is 9.7 W. At 10 ns, it has a minimum of 2.1 W. Above that, the body diode conducts for longer and the loss increases slowly, to 2.7 W at 100 ns.

The curve is not symmetrical. A dead time that is 10 ns too short costs much more than one that is 90 ns too long. The model has gate drivers with no timing error, so 20 ns is a safer value than the optimum.

The model repeats the gate charge of the datasheet, 38.6 nC against a typical 40 nC. The recovery model is fitted at 1000 A/µs. In the converter, the current changes at more than 20,000 A/µs, because the model has no package or board inductance. The recovery loss, about 0.56 W, is therefore an extrapolation.

## Fast substitute model: fit it the way it is used

A linear step for each switching period replaces the bridge, motor and controller. Two decisions were necessary:

- **The signs of the phase currents are inputs.** They represent the diode voltage in the dead time, which a linear model of the currents cannot show.
- **The fit uses a free run.** A least-squares fit of one step only does not control the error that builds up when the model uses its own output. A second fit over complete runs decreases this error.

The RMS current error is 1.14 % in eight runs that were not in the fit. The worst run has 2.1 %. The largest error, 22 %, occurs at the start of a run. The model is about 200 times faster than the switching model, but only about 4 times faster than the averaged model. The averaged model stays valid when a parameter changes, so it is often the better choice.

## Verification

The device data come from public datasheets. There is no measured drive or converter in this comparison. At 175 °C, the loss at 16 kHz is 171 W for the SiC MOSFET and 331 W for the IGBT, so the choice of device stays the same. The SiC switching energy at 175 °C is not in the datasheet, and we used the value at 25 °C.

## To change the model

The q-axis inductance has a strong effect on the ripple. With 20 % less, the ripple at 16 kHz is 9.7 %. With 30 % less, it is 10.8 % and exceeds the limit. Use the inductance at rated current. The SiC result assumes the fast edges of the datasheet test. At 16 kHz, the switching loss is only 8 W, so there is a large reserve for slower edges.

## Next steps

None of these steps is done.

1. **Add magnetic saturation.** The recommended frequency has a reserve of only 20 to 30 % in inductance. This step shows if 16 kHz is still sufficient at rated current. It needs a flux map of the motor.
2. **Use switching energy at the real gate resistance.** Motor drives often use slower edges to protect the insulation. The SiC drive stays below 200 W until its switching energy is 8.7 times higher, or 4.7 times with the on-resistance at 175 °C. A double-pulse test would show how much of this reserve a real drive uses.
3. **Connect the loss to a thermal model.** The loss increases with temperature, by 77 W for the IGBT between 25 °C and 175 °C. A thermal model would give the real operating temperature and the size of the heat sink. It needs the thermal resistances of the device and the heat sink.
4. **Add package and board inductance to the buck converter.** It would show the voltage peak and the correct recovery loss. It needs the loop inductance of a board.
