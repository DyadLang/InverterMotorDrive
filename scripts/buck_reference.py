"""Independent check of the buck converter: an averaged model and hand formulas in plain Python.

It shares no code with the Dyad model. The switches are replaced by the duty cycle times the supply voltage.

    python scripts/buck_reference.py
"""
import cmath
import json
from math import degrees, pi

V, L, RL, C, RC, F = 48.0, 10e-6, 5e-3, 100e-6, 5e-3, 200e3
WI, WZ, WP = 2350.0, 2 * pi * 5.03e3, 2 * pi * 150e3
RON, DEAD, VD = 3.8e-3, 40e-9, 0.75


def load_step(i_step=5.0, t_step=1.5e-3, t_end=2e-3, h=5e-9, curve=None):
    """Averaged converter from a cold start. Returns the lowest and highest output voltage after the step.
    A list in `curve` receives the time and the output voltage of every step."""
    def slopes(t, x):
        i, v, x1, x2, x3 = x
        i_load = lambda u: u / 2.4 + (i_step if t > t_step else 0.0)
        out = v
        for _ in range(3):
            out = v + RC * (i - i_load(out))
        e = 12 * min(t / 1e-3, 1) - out
        y1 = x1 + WP / WZ * (e - x1)
        y2 = x2 + WP / WZ * (y1 - x2)
        duty = min(max(x3, 0), 0.9)
        return ((duty * V - (RL + RON) * i - out) / L, (i - i_load(out)) / C, WP * (e - x1), WP * (y1 - x2), WI * y2), out
    x, t, low, high = (0.0,) * 5, 0.0, 99.0, 0.0
    for n in range(round(t_end / h)):
        k1, out = slopes(t, x)
        k2, _ = slopes(t + h, tuple(a + h * b for a, b in zip(x, k1)))
        x = tuple(a + h / 2 * (b + c) for a, b, c in zip(x, k1, k2))
        t += h
        if curve is not None:
            curve.append((t, out))
        if t > t_step:
            low, high = min(low, out), max(high, out)
    return low, high


def loop_gain(f, r_load=2.4):
    s = 2j * pi * f
    zc = RC + 1 / (s * C)
    zo = zc * r_load / (zc + r_load)
    return WI / s * ((1 + s / WZ) / (1 + s / WP)) ** 2 * V * zo / (zo + s * L + RL + RON)


def margin():
    fs = [10 ** (3 + 3 * n / 60000) for n in range(60000)]
    for a, b in zip(fs, fs[1:]):
        if a > 6e3 and abs(loop_gain(a)) > 1 >= abs(loop_gain(b)):
            return b, 180 + degrees(cmath.phase(loop_gain(b)))


def ripple():
    """Peak-to-peak inductor current, and output ripple of the capacitor and its resistance."""
    d = 12 / V
    di = (V - 12) * d / (L * F)
    t_on, t = d / F, 1 / F
    # The capacitor voltage is a chain of parabolas. Sampling them is simpler than the closed formula
    vs, q, n = [], 0.0, 20000
    for k in range(n):
        x = k / n * t
        i = -di / 2 + di * x / t_on if x < t_on else di / 2 - di * (x - t_on) / (t - t_on)
        q += i * t / n
        vs.append(q / C + RC * i)
    return di, max(vs) - min(vs)


def conduction(i_out):
    """Channel, winding and dead-time diode loss with the exact triangle current."""
    di, _ = ripple()
    rms2 = i_out ** 2 + di ** 2 / 12
    return {"channels": RON * rms2, "winding": RL * rms2, "capacitor": RC * di ** 2 / 12, "dead_time_diode": 2 * DEAD * F * VD * i_out}


if __name__ == "__main__":
    low, high = load_step()
    f, pm = margin()
    di, dv = ripple()
    print(json.dumps({"step_low": low, "step_high": high, "crossover": f, "phase_margin": pm, "inductor_ripple": di, "output_ripple": dv,
                      "loss_5A": conduction(5), "loss_10A": conduction(10)}, indent=1))
