#!/usr/bin/env python3
"""Makes Verbly's start and stop sounds (Verbly/DictationSounds/*.wav), so they can be tuned and remade.

    python3 design/sounds/make-sounds.py

Needs numpy. Every start sound is at most 0.15 s long: DictationController drops the first
0.15 s of each recording, so the mic does not pass the start sound on to Whisper. The stop
sounds mirror the start sounds (they go down where those go up) and are kept as short.
"""
import wave
from pathlib import Path

import numpy as np

RATE = 44_100
OUT = Path(__file__).resolve().parents[2] / "Verbly" / "DictationSounds"
MAX_SECONDS = 0.15


def envelope(n, attack=0.004, decay=0.035):
    t = np.arange(n) / RATE
    env = np.exp(-t / decay)
    a = int(attack * RATE)
    env[:a] *= np.linspace(0, 1, a) ** 2
    # A short fade at the very end, so the sound never stops with a click.
    tail = int(0.01 * RATE)
    env[-tail:] *= np.linspace(1, 0, tail)
    return env


def tone(seconds, start_hz, end_hz=None, harmonics=((1, 1.0),), attack=0.004, decay=0.035):
    n = int(seconds * RATE)
    end_hz = end_hz or start_hz
    # A smooth (exponential) glide from start_hz to end_hz.
    freq = start_hz * (end_hz / start_hz) ** (np.arange(n) / n)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    wave_ = sum(amp * np.sin(k * phase) for k, amp in harmonics)
    return wave_ * envelope(n, attack, decay)


def soft():
    """A warm, round "boop" that rises a little. The default."""
    return tone(0.14, 520, 620, harmonics=((1, 1.0), (2, 0.12)), attack=0.006, decay=0.04)


def rise():
    """Two quick, soft notes going up, like "on"."""
    first = tone(0.06, 660, harmonics=((1, 1.0), (2, 0.08)), attack=0.004, decay=0.03)
    second = tone(0.09, 880, harmonics=((1, 1.0), (2, 0.08)), attack=0.004, decay=0.035)
    out = np.zeros(int(0.15 * RATE))
    out[: len(first)] += first
    start = int(0.055 * RATE)
    out[start : start + len(second)] += second
    return out


def bubble():
    """A small water drop: a fast upward sweep."""
    return tone(0.09, 380, 1100, harmonics=((1, 1.0),), attack=0.003, decay=0.03)


def click():
    """A very short, muted wooden tick."""
    rng = np.random.default_rng(7)
    n = int(0.05 * RATE)
    noise = rng.standard_normal(n)
    # A crude low-pass, so the noise sounds like wood and not like hiss.
    kernel = np.ones(12) / 12
    noise = np.convolve(noise, kernel, mode="same") * 0.6
    body = tone(0.05, 1500, 1300, harmonics=((1, 1.0),), attack=0.001, decay=0.006)
    return (noise * envelope(n, 0.001, 0.004) + body)


def soft_stop():
    """Soft, going down a little: "done"."""
    return tone(0.14, 620, 500, harmonics=((1, 1.0), (2, 0.12)), attack=0.006, decay=0.04)


def fall():
    """Rise in reverse: two soft notes going down, like "off"."""
    first = tone(0.06, 880, harmonics=((1, 1.0), (2, 0.08)), attack=0.004, decay=0.03)
    second = tone(0.09, 660, harmonics=((1, 1.0), (2, 0.08)), attack=0.004, decay=0.035)
    out = np.zeros(int(0.15 * RATE))
    out[: len(first)] += first
    start = int(0.055 * RATE)
    out[start : start + len(second)] += second
    return out


def bubble_stop():
    """A drop going down: a fast downward sweep."""
    return tone(0.09, 1000, 360, harmonics=((1, 1.0),), attack=0.003, decay=0.03)


def click_stop():
    """The click, a little lower, so start and stop sound different."""
    rng = np.random.default_rng(11)
    n = int(0.05 * RATE)
    noise = np.convolve(rng.standard_normal(n), np.ones(16) / 16, mode="same") * 0.6
    body = tone(0.05, 1100, 950, harmonics=((1, 1.0),), attack=0.001, decay=0.007)
    return noise * envelope(n, 0.001, 0.004) + body


def write(name, samples, peak=0.5):
    assert len(samples) / RATE <= MAX_SECONDS + 1e-9, f"{name} is longer than {MAX_SECONDS} s"
    samples = samples / np.max(np.abs(samples)) * peak
    pcm = (samples * 32767).astype("<i2")
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(pcm.tobytes())
    print(f"{name}.wav  {len(samples) / RATE * 1000:.0f} ms")


if __name__ == "__main__":
    write("VerblyStartSoft", soft())
    write("VerblyStartRise", rise())
    write("VerblyStartBubble", bubble())
    write("VerblyStartClick", click(), peak=0.45)
    write("VerblyStopSoft", soft_stop())
    write("VerblyStopFall", fall())
    write("VerblyStopBubble", bubble_stop())
    write("VerblyStopClick", click_stop(), peak=0.45)
