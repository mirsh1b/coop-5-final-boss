#!/usr/bin/env python3
"""Recreate the two original local presentation cues. Stdlib only, no samples."""

import argparse
import math
from pathlib import Path
import struct
import wave

RATE = 44_100
TAU = math.tau


def smooth(x: float) -> float:
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def envelope(t: float, attack: float, release: float, length: float) -> float:
    return smooth(t / attack) * smooth((length - t) / release)


def latch(t: float) -> float:
    # A quiet, single soft wooden latch with a short, pitched surface tap.
    return envelope(t, 0.0035, 0.045, 0.112) * (
        0.72 * math.sin(TAU * (1284 * t - 1560 * t * t)) * math.exp(-t * 58)
        + 0.46 * math.sin(TAU * 822 * t) * math.exp(-t * 41)
        + 0.22 * math.sin(TAU * 2190 * t) * math.exp(-t * 144)
    )


def reed(t: float, length: float, pitch: float) -> float:
    if t <= 0.0 or t >= length:
        return 0.0
    phase = TAU * (pitch * t - 19 * t * t)
    breath = math.sin(TAU * 17 * t)
    return envelope(t, 0.011, 0.062, length) * math.exp(-t * 5.2) * (
        0.74 * math.sin(phase + 0.12 * breath)
        + 0.23 * math.sin(2 * phase)
        + 0.12 * math.sin(3 * phase - 0.3)
        + 0.045 * math.sin(4 * phase + 0.12)
    )


def ally(t: float) -> float:
    # A two-note descending signal, with a different rhythm/timbre than Ready
    # or the original long rising rescue sound. Centered in mono for clarity.
    return 0.95 * reed(t, 0.102, 783.99) + 0.84 * reed(t - 0.115, 0.143, 554.37)


def write(path: Path, sound, length: float, peak: float) -> None:
    samples = [sound(frame / RATE) for frame in range(round(RATE * length))]
    scale = peak * 32767 / max(map(abs, samples))
    samples[0] = samples[-1] = 0
    with wave.open(str(path), 'wb') as out:
        out.setparams((1, 2, RATE, 0, 'NONE', 'not compressed'))
        out.writeframes(struct.pack(f'<{len(samples)}h', *(round(v * scale) for v in samples)))


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('directory', nargs='?', type=Path,
                     default=Path(__file__).resolve().parents[2] / 'addons/boss_audio/sfx')
    args = cli.parse_args()
    args.directory.mkdir(parents=True, exist_ok=True)
    write(args.directory / 'ui_confirm_soft.wav', latch, 0.116, 0.157)
    write(args.directory / 'ally_call.wav', ally, 0.264, 0.49)
