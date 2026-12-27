# Build the motor drive by hand

You start with an empty model. You finish with the plot of torque ripple. You do not need the agent.
The parts come from this library, the Dyad standard library and ElectricDriveComponents.

## Build the drive

1. Put the `ElectricDriveComponents` folder next to the demo folder. Open the `InverterMotorDrive` folder in Dyad Studio.
2. Make a new file `my_drive.dyad` in the `dyad` folder.
3. Copy this text into the file.

```dyad
component MyDrive
  extends DriveData()
  supply = DCSupply(V = V_dc)
  request = BlockComponents.Sources.Step(height = torque, start_time = t_step)
  reference = ElectricDriveComponents.CurrentReference(i_max = i_max, p = p, Rs = Rs, Ld = Ld, Lq = Lq, psi_m = psi_m)
  controller = FieldOrientedController(Ts = 1 / f_sw, w_bw = w_bw, p = p, Rs = Rs, Ld = Ld, Lq = Lq, psi_m = psi_m)
  bridge = AveragedBridge(f_sw = f_sw, R_on = R_on, E_sw = E_sw)
  current_sensor = PhaseCurrentSensor()
  motor = ThreePhasePMSM(i_d = initial 0, i_q = initial 0, p = p, Rs = Rs, Ld = Ld, Lq = Lq, psi_m = psi_m)
  bench = RotationalComponents.Sources.ConstantVelocity(w_fixed = w_bench)
  fixed = RotationalComponents.Components.Fixed()
relations
  initial motor.shaft.phi = 0
  connect(supply.dc_p, bridge.dc_p)
  connect(supply.dc_n, bridge.dc_n)
  connect(bridge.a, current_sensor.in_a)
  connect(bridge.b, current_sensor.in_b)
  connect(bridge.c, current_sensor.in_c)
  connect(current_sensor.out_a, motor.a)
  connect(current_sensor.out_b, motor.b)
  connect(current_sensor.out_c, motor.c)
  connect(motor.shaft, bench.spline)
  connect(motor.housing, fixed.spline, bench.support)
  connect(request.y, reference.tau_ref)
  connect(reference.i_d_ref, controller.i_d_ref)
  connect(reference.i_q_ref, controller.i_q_ref)
  connect(supply.v_dc, reference.v_dc, controller.v_dc)
  connect(controller.duty_a, bridge.duty_a)
  connect(controller.duty_b, bridge.duty_b)
  connect(controller.duty_c, bridge.duty_c)
  connect(current_sensor.i_a, controller.i_a)
  connect(current_sensor.i_b, controller.i_b)
  connect(current_sensor.i_c, controller.i_c)
  connect(motor.phi, controller.phi)
  connect(motor.w, controller.w, reference.w)
end

analysis MyTorqueStep
  extends TransientAnalysis(stop = 0.025)
  model = MyDrive()
end
```

You can also drag each part into the diagram and connect the ports in the same order.

## Run the averaged version

4. Save the file. Dyad compiles the model.
5. Run `MyTorqueStep`.
6. Plot `motor.tau_em` from 20 ms to 25 ms. The torque is 32 N·m and almost flat.
   The first milliseconds show a start-up pulse, because the controller starts with zero current at full speed.

## Swap the bridge

7. Change `AveragedBridge` to `SwitchingBridge` in the `bridge` line. Do not change anything else.
8. Save the file.
9. Run `MyTorqueStep` again.
10. Plot `motor.tau_em` again. The mean is still 32 N·m. The torque now moves up and down by 4.2 N·m.

## Choose the frequency

11. Change the first line of the component to `extends DriveData(f_sw = 16e3)`.
12. Save the file and run `MyTorqueStep`. The ripple falls to 2.7 N·m, which is below 10 % of the torque.
13. Plot `bridge.P_loss`. The curve crosses 200 W in each period. These lines give the mean, 191 W:

```julia
sol = InverterMotorDrive.MyTorqueStep().sol
t = 0.02:1e-6:0.025
sum(sol(t, idxs = sol.prob.f.sys.bridge.P_loss).u) / length(t)
```

## Check the phase margin

A clocked controller has no direct linear form. The library has a continuous copy, `CurrentLoop`, with the same data.

14. Open the Julia terminal in the `InverterMotorDrive` folder and type these lines. The first value is the phase margin, 65°.

```julia
using InverterMotorDrive
include("scripts/margins.jl")
classical_margins(InverterMotorDrive.QLoopMargins(f_sw = 16e3).S)
```

The report of the analysis shows 43.8°. That value is a lower bound from the sensitivity peak.

## Clean up

15. Delete `my_drive.dyad`.
