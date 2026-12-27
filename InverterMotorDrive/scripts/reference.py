"""Independent check of the torque ripple: a switching drive written in plain Python.

It shares no code with the Dyad model. The gate edges are calculated exactly from the duty
cycles, and the motor equations are integrated from one edge to the next.

    python scripts/reference.py [f_sw in Hz ...]
"""
import cmath
import json
import math
import sys
from math import cos, pi, sin, sqrt

P, RS, LD, LQ, PSI = 4, 0.05, 0.2e-3, 0.4e-3, 0.08
VDC, RON, VF, TDEAD = 400.0, 20e-3, 1.5, 0.5e-6
WE = P * 3000 * 2 * pi / 60
SHIFT = (0.0, -2 * pi / 3, 2 * pi / 3)


def torque(i_d, i_q):
    return 1.5 * P * (PSI * i_q + (LD - LQ) * i_d * i_q)


def least_current(tau):
    """d/q currents that give `tau` with the least current, by a search over the current angle."""
    best = None
    for n in range(20001):
        i_d = -40 * n / 20000
        i_q = tau / (1.5 * P * (PSI + (LD - LQ) * i_d))
        s = i_d**2 + i_q**2
        if best is None or s < best[0]:
            best = (s, i_d, i_q)
    return best[1:]


def simulate(f_sw, tau_ref=32.0, t_step=2e-3, t_end=0.02, t_from=0.015, h=2e-7):
    ts, w_bw = 1 / f_sw, 2 * pi * 500
    w_dist = 0.2 * w_bw
    target = least_current(tau_ref)
    i_d = i_q = x_d = x_q = 0.0
    u_applied = (0.0, 0.0)
    trace = []

    def slopes(t, d, q, upper):
        """Upper gate per phase: 1 upper on, 0 lower on, None both off."""
        v_d = v_q = 0.0
        for k in range(3):
            a = WE * t + SHIFT[k]
            i = d * cos(a) - q * sin(a)
            if upper[k] is None:
                v = -VF if i > 0 else VDC + VF
            else:
                v = upper[k] * VDC - RON * i
            v_d += 2 / 3 * v * cos(a)
            v_q -= 2 / 3 * v * sin(a)
        return (v_d - RS * d + WE * LQ * q) / LD, (v_q - RS * q - WE * (LD * d + PSI)) / LQ

    for k in range(round(t_end * f_sw)):
        t0 = k * ts
        ref = target if t0 >= t_step - 1e-12 else (0.0, 0.0)
        # The voltage from the last tick is applied now, at the angle in the middle of this period
        a = WE * (t0 + 0.5 * ts)
        ua = [u_applied[0] * cos(a + s) - u_applied[1] * sin(a + s) for s in SHIFT]
        mid = (max(ua) + min(ua)) / 2
        duty = [0.5 + (u - mid) / VDC for u in ua]
        # New voltage for the next period. No limit is needed at this operating point
        e_d, e_q = ref[0] - i_d, ref[1] - i_q
        u_d = w_bw * LD * e_d + x_d - (w_dist * LD - RS) * i_d - WE * LQ * i_q
        u_q = w_bw * LQ * e_q + x_q - (w_dist * LQ - RS) * i_q + WE * (LD * i_d + PSI)
        x_d += ts * w_bw * w_dist * LD * e_d
        x_q += ts * w_bw * w_dist * LQ * e_q
        u_applied = (u_d, u_q)
        # The carrier rises from 0 to 1 and falls back, so each gate edge follows from the duty cycle
        c = TDEAD * f_sw
        edges = {0.0, ts / 2, ts}
        for d in duty:
            for x in (d - c, d + c):
                edges |= {x * ts / 2, ts - x * ts / 2}
        edges = sorted(e for e in edges if 0 <= e <= ts)
        for e0, e1 in zip(edges, edges[1:]):
            m = (e0 + e1) / 2
            carrier = 2 * m / ts if m < ts / 2 else 2 - 2 * m / ts
            up = [1 if d - c > carrier else 0 if d + c < carrier else None for d in duty]
            n = max(1, int((e1 - e0) / h) + 1)
            dt = (e1 - e0) / n
            for j in range(n):
                t = t0 + e0 + j * dt
                k1 = slopes(t, i_d, i_q, up)
                k2 = slopes(t + dt / 2, i_d + dt / 2 * k1[0], i_q + dt / 2 * k1[1], up)
                k3 = slopes(t + dt / 2, i_d + dt / 2 * k2[0], i_q + dt / 2 * k2[1], up)
                k4 = slopes(t + dt, i_d + dt * k3[0], i_q + dt * k3[1], up)
                i_d += dt / 6 * (k1[0] + 2 * k2[0] + 2 * k3[0] + k4[0])
                i_q += dt / 6 * (k1[1] + 2 * k2[1] + 2 * k3[1] + k4[1])
                trace.append((t + dt, dt, torque(i_d, i_q), sqrt(i_d**2 + i_q**2)))
    steady = [r for r in trace if r[0] >= t_from]
    taus = [r[2] for r in steady]
    mean = sum(r[1] * r[2] for r in steady) / sum(r[1] for r in steady)
    return {"mean_torque": mean, "torque_ripple": max(taus) - min(taus), "peak_current": max(r[3] for r in trace)}


def phase_margin(f_sw):
    """Phase margin of the q-axis current loop in degrees, with an exact delay of 1.5 samples."""
    Rs, Ld, Lq, w = 0.05 + 0.02, 0.2e-3, 0.4e-3, 4 * 3000 * 2 * math.pi / 60
    w_bw = 2 * math.pi * 500
    w_dist = 0.2 * w_bw

    def loop(s):
        delay = cmath.exp(-1.5 * s / f_sw)
        c = lambda l: (w_bw * l + w_bw * w_dist * l / s + w_dist * l - 0.05) * delay
        motor = [[Ld * s + Rs, -w * Lq], [w * Ld, Lq * s + Rs]]
        control = [[c(Ld), w * Lq * delay], [-w * Ld * delay, c(Lq)]]
        det = lambda m: m[0][0] * m[1][1] - m[0][1] * m[1][0]
        # The loop is opened at the q-axis current measurement, with the d-axis loop closed
        closed = [[motor[r][k] + control[r][k] for k in (0, 1)] for r in (0, 1)]
        opened = [[motor[r][k] + (control[r][k] if k == 0 else 0) for k in (0, 1)] for r in (0, 1)]
        return det(closed) / det(opened) - 1

    values = [loop(2j * math.pi * 10 ** (1 + 4 * n / 40000)) for n in range(40000)]
    return min(180 - abs(math.degrees(cmath.phase(b))) for a, b in zip(values, values[1:]) if (abs(a) - 1) * (abs(b) - 1) <= 0)


if __name__ == "__main__":
    out = {f: {**simulate(float(f)), "phase_margin": phase_margin(float(f))} for f in (sys.argv[1:] or ["10000", "12000", "16000", "20000"])}
    print(json.dumps(out, indent=1))
