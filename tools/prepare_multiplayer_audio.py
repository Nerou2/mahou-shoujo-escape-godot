"""Prepare a separate Godot project with offline voice and footfall processing.

Run on a clean checkout with Python 3.10+, Git and NumPy 2. The source tree
and its imported resources are never modified. Only tracked files are copied.
"""

import argparse
import os
import shutil
import subprocess
import wave
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from numpy.lib.stride_tricks import sliding_window_view as windows


def db(p):
    return 10 * np.log10(np.maximum(1.0e-14, p))


N = 1536
H = N // 4
win = np.hanning(N)
f = np.fft.rfftfreq(N, 1 / 48000)
norm = 2 / (N * (win @ win))


def ramp(x, lo, hi):
    t = np.clip((x - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def smooth(x, k):
    k = np.asarray(k, dtype=float)
    return np.convolve(
        np.pad(x, (len(k) // 2, len(k) // 2), mode="edge"), k / k.sum(), mode="valid"
    )


def envelope(x):
    # 8ms frames, off-line lookahead catches the start of short fricatives.
    return smooth(
        np.maximum(x, 0.72 * np.maximum(np.r_[x[0], x[:-1]], np.r_[x[1:], x[-1]])), [1, 3, 6, 3, 1]
    )


def tonal_curve():
    highpass = 1 / np.sqrt(1 + (68 / np.maximum(f, 1)) ** 6)
    highpass[0] = 0.0
    # Gentle tilt, with more headroom in the top octave for narrow digital whines.
    soften = np.interp(
        f,
        [0, 400, 950, 1600, 2300, 3200, 4800, 7000, 9800, 12000, 14500, 17000, 19800, 24000],
        [0, 0, 0, 0.28, 0.95, 1.55, 1.25, 1.3, 1.6, 2.6, 5.0, 10, 23, 36],
    )
    return highpass * 10.0 ** (-soften / 20)


base = tonal_curve()
press_curve = ramp(f, 1150, 2550) * (1.0 - ramp(f, 3550, 6300))
sib_curve = ramp(f, 2800, 5500) * (1.0 - 0.18 * ramp(f, 12000, 16000))
air_curve = ramp(f, 8400, 13300)


def restore(x):
    # A few original clips hit the 16-bit rails for 2 to 4 consecutive samples.
    # Reconstruct only smooth, short plateaux from their bordering slopes.
    hits = np.abs(x) >= 32766 / 32768
    if hits.any():
        edges = np.diff(np.r_[0, hits, 0])
        for i, j in zip(np.flatnonzero(edges == 1), np.flatnonzero(edges == -1)):
            if j - i < 2 or j - i > 5 or i < 3 or j + 2 >= len(x):
                continue
            a, b = x[i - 1], x[j]
            if a * b < 0.90:
                continue
            t = np.arange(1, j - i + 1) / (j - i + 1)
            ya = (x[i - 1] - x[i - 2]) * (j - i + 1)
            yb = (x[j + 1] - x[j]) * (j - i + 1)
            y = (1 - t) ** 2 * ((1 + 2 * t) * a + t * ya) + t**2 * ((3 - 2 * t) * b + (t - 1) * yb)
            if np.abs(y).max() <= 1.055 and (x[i:j] * y >= 0.9999).all():
                x[i:j] = y
    pad = np.pad(x, (N, N + (-len(x)) % H))
    fr = np.lib.stride_tricks.sliding_window_view(pad, N)[::H]
    ft = np.fft.rfft(fr * win, axis=1)
    pwr = np.abs(ft) ** 2 * norm

    def band(a, b):
        return pwr[:, np.searchsorted(f, a) : np.searchsorted(f, b)].sum(1)

    total = db(band(90, 22000))
    prs = db(band(2000, 4850))
    ess = db(band(4850, 11500))
    air = db(band(11500, 18500))
    # Relative and absolute detectors prevent dulling softly voiced consonants.
    sibilance = envelope(
        ramp(ess, -42, -18) * (0.8 + 5.6 * ramp(ess - total, -19, -3.5))
        + 1.45 * ramp(ess, -21, -10)
    )
    presence = envelope(
        ramp(prs, -36, -16) * (0.25 + 3.6 * ramp(prs - total, -16, -2.5))
        + 0.9 * ramp(prs, -18, -10)
    )
    airnoise = envelope(ramp(air, -48, -21) * (0.6 + 1.8 * ramp(air - total, -28, -8)))
    # Lower only the very quiet noise floor. No hard gating or per-bin holes.
    quiet = 6.0 * smooth(1.0 - ramp(total, -74, -51), np.hanning(13))
    # Narrow upper-mid resonances get a little more reduction near the resonant peak.
    res = np.zeros_like(pwr)
    for freq in (1700, 2300, 3150, 4300, 5900):
        ene = db(band(freq * 0.86, freq * 1.16))
        other = db(band(freq * 0.60, freq * 0.86) + band(freq * 1.16, freq * 1.48))
        mask = envelope(ramp(ene, -32, -14) * ramp(ene - other, 0.0, 11.0))
        res += 1.65 * mask[:, None] * np.exp(-0.5 * ((f - freq) / (0.18 * freq)) ** 2)
    cut = (
        sibilance[:, None] * sib_curve
        + presence[:, None] * press_curve
        + airnoise[:, None] * air_curve
        + res
        + quiet[:, None]
    )
    ft *= base * np.exp((-np.log(10) / 20.0) * cut)
    # Perfect overlap-add reconstruction away from the gain changes.
    frames = np.fft.irfft(ft, n=N, axis=1) * win
    signal = np.zeros_like(pad)
    weights = np.zeros_like(pad)
    for shift in range(N // H):
        block = frames[shift :: N // H].reshape(-1)
        a = shift * H
        signal[a : a + block.size] += block
        weights[a : a + block.size] += np.tile(win**2, block.size // N)
    y = signal[N : N + len(x)] / weights[N : N + len(x)]
    # Smooth true excursions in the time domain, preserving microdynamics between loud syllables.
    block = 240
    ypad = np.pad(y, (0, (-len(y)) % block))
    segments = ypad.reshape(-1, block)
    peaks = db(np.max(abs(segments), axis=1) ** 2)
    rms = db(np.mean(segments**2, axis=1))
    reduction = np.maximum(np.maximum(peaks + 2.1, 0.0), np.maximum(rms + 9.0, 0.0) * 0.48)
    extended = np.lib.stride_tricks.sliding_window_view(
        np.pad(reduction, (10, 4), mode="edge"), 15
    ).max(1)
    reduction = smooth(extended, np.hanning(13))
    g = np.interp(np.arange(len(y)), np.arange(len(reduction)) * block + block * 0.5, reduction)
    y *= 10.0 ** (-g / 20)
    y *= min(1.0, 0.82 / np.abs(y).max())
    y[:144] *= ramp(np.arange(144), 0, 143)
    y[-240:] *= ramp(np.arange(240), 0, 239)[::-1]
    assert np.all(np.isfinite(y))
    return y


def group(name):
    kind = name.split("/")[-2]
    if kind in ["recovering", "exhausted", "recovering_muffled", "exhausted_muffled"]:
        return kind
    if kind in ["climax", "climax_muffled", "strained_muffled"]:
        return "peak"
    if kind in ["gag_tense", "gag_effort", "gag_murmur"]:
        return "effort"
    if kind in ["high", "rest", "tight", "tight_progress", "miss", "loose", "interrupted"]:
        return "trial"


def measure(x):
    block = 240
    m = np.pad(x * x, (0, (-len(x)) % block)).reshape(-1, block).mean(1)
    act = m[m > max(m.max() * 0.01, 1e-5)]
    fast = np.convolve(m, np.ones(4) / 4, "valid")
    return db(np.array([abs(x).max() ** 2, fast.max(), act.mean(), m.mean()]))


def tame(x, primary):
    pad = np.pad(x, (N, N + (-len(x)) % H))
    fr = windows(pad, N)[::H]
    ft = np.fft.rfft(fr * win, axis=1)
    power = np.abs(ft) ** 2 * norm
    total = db(power.sum(1))
    # Reduce booming notes and sharp vowels only while a loud band dominates.
    for a, b, center, width, depth in [
        (220, 500, 350, 146, 3.4),
        (1100, 2550, 1770, 710, 2.8),
        (2900, 6800, 4250, 1880, 1.8),
    ]:
        level = db(power[:, (f >= a) & (f <= b)].sum(1))
        reduction = depth * smooth(
            ramp(level, -30, -10) * ramp(level - total, -11, -0.9), np.hanning(9)
        )
        ft *= 10 ** (
            -reduction[:, None] * np.exp(-0.5 * ((f[None, :] - center) / width) ** 2) / 20.0
        )
    rec = np.fft.irfft(ft, n=N, axis=1) * win
    restored = np.zeros_like(pad)
    weights = np.zeros_like(pad)
    for shift in range(N // H):
        region = rec[shift :: N // H].reshape(-1)
        start = shift * H
        restored[start : start + len(region)] += region
        weights[start : start + len(region)] += np.tile(win**2, len(region) // N)
    y = restored[N : N + len(x)] / weights[N : N + len(x)]
    # Match loudness between variants, then catch individual short bursts with lookahead.
    _, _, active, _ = measure(y)
    trim = (
        (1.8 + 0.68 * max(0.0, active + 18.2))
        if primary
        else (1.25 + 0.6 * max(0.0, active + 16.2))
    )
    y *= 10 ** (-trim / 20)
    z = np.pad(y, (0, (-len(y)) % 240)).reshape(-1, 240)
    peak = db(np.square(abs(z).max(1)))
    rms = db(np.convolve(np.mean(z * z, 1), np.ones(4) / 4, "same"))
    gain = np.maximum(
        0.0,
        np.maximum(peak + (7.8 if primary else 6.5), 0.84 * (rms + (16.2 if primary else 14.4))),
    )
    # Gain starts a little before the transient and releases smoothly over ~100ms.
    gain = windows(np.pad(gain, (17, 6), mode="edge"), 24).max(1)
    gain = smooth(gain, np.hanning(15))
    y *= 10 ** (-np.interp(np.arange(len(y)), np.arange(len(gain)) * 240 + 120, gain) / 20)
    y *= min(1.0, 10 ** ((-7.5 if primary else -6.2) / 20.0) / abs(y).max())
    y[:144] *= ramp(np.arange(144), 0, 143)
    y[-240:] *= ramp(np.arange(240), 0, 239)[::-1]
    assert y.shape == x.shape and np.isfinite(y).all() and 0.0 < abs(y).max() < 0.5
    return y


def level(x, rate):
    width = round(rate * 0.02)
    summed = np.r_[0.0, np.cumsum(x * x)]
    return db(
        np.array(
            [np.max(abs(x)) ** 2, np.max(summed[width:] - summed[:-width]) / width, np.mean(x * x)]
        )
    )


def action_voice(x):
    # De-ess and repair identically to the previous release.
    y = restore(x.copy())
    # A gentle look-ahead leveler, but with less reduction on dialogue.
    block = 240
    samples = np.pad(y, (0, (-len(y)) % block)).reshape(-1, block)
    peaks = db(np.max(np.abs(samples), axis=1) ** 2)
    rms = db(np.convolve(np.mean(samples**2, axis=1), np.ones(4) / 4, "same"))
    reduction = np.maximum(0.0, np.maximum(peaks + 4.8, 0.8 * (rms + 12.0)))
    hold = np.lib.stride_tricks.sliding_window_view(
        np.pad(reduction, (17, 6), mode="edge"), 24
    ).max(axis=1)
    envelope = smooth(hold, np.hanning(15))
    gain = np.interp(np.arange(len(y)), np.arange(len(envelope)) * block + block * 0.5, envelope)
    y *= 10.0 ** (-gain / 20.0)
    return y * min(1.0, 10 ** (-4.6 / 20) / np.max(abs(y)))


def footfall(x, rate):
    # Dip only the brief impact. Keep the softer tail and the original sample rate.
    t = np.arange(len(x))
    peak_at = np.argmax(abs(x))
    headroom = max(0.0, level(x, rate)[0] + 4.0)
    envelope = 1.0 - ramp(t, peak_at + rate * 0.002, peak_at + rate * 0.025)
    y = x * 10.0 ** (-envelope * headroom / 20.0)
    return y * min(1.0, 10 ** (-3.95 / 20) / np.max(abs(y)))


ACTION_CUES = {
    "alarm_trap",
    "escaped",
    "exit_pass",
    "gate_open",
    "hadouken",
    "hadouken_power",
    "hooked",
    "monitor_pass",
    "rare_tape",
    "spell_failed",
}


def process(path):
    heel = path.parent.parts[-2:] == ("audio", "hop")
    with wave.open(str(path), "rb") as src:
        params = src.getparams()
        if (params.nchannels, params.sampwidth, params.framerate) != (
            1,
            2,
            44100 if heel else 48000,
        ):
            raise ValueError(f"Unexpected PCM format: {path}")
        raw = src.readframes(params.nframes)
    x = np.frombuffer(raw, "<i2").astype("f8") / 32768.0
    if len(x) != params.nframes or len(x) < 960:
        raise ValueError(f"Short or incomplete clip: {path.name}")
    if heel:
        y = footfall(x, params.framerate)
    elif (
        path.parent.parent.name == "field"
        and path.parent.name in ACTION_CUES
        and path.name in ("1-01.wav", "2-01.wav")
    ):
        y = action_voice(x)
    else:
        y = restore(x)
        category = group(path.as_posix())
        if category:
            # Preserve the 16-bit boundary between the original mastering passes.
            y = np.round(y * 32768).astype("<i2").astype("f8") / 32768
            y = tame(y, category.startswith(("exhausted", "recovering")))
    if y.shape != x.shape or not np.isfinite(y).all() or np.max(np.abs(y)) >= 1:
        raise ValueError(f"Invalid output: {path.name}")
    with wave.open(str(path), "wb") as dest:
        dest.setparams(params)
        dest.writeframes(np.round(y * 32768).astype("<i2").tobytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path, help="new directory outside this repository")
    parser.add_argument("--workers", type=int, default=min(os.cpu_count() or 1, 4))
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[1]
    target = args.destination.resolve()
    if args.workers < 1:
        parser.error("workers must be positive")
    if target.exists() or target.is_relative_to(source):
        parser.error("choose a new directory outside the source tree")
    paths = subprocess.check_output(["git", "ls-files", "-z"], cwd=source).decode("utf-8")
    if "project.godot" not in paths.split("\0"):
        parser.error("run this script from a Git checkout of the game")
    target.mkdir(parents=True)
    for item in paths.split("\0"):
        if not item:
            continue
        original = source / item
        if not original.resolve().is_relative_to(source) or not original.is_file():
            raise ValueError(f"Missing or external file: {item}")
        dest = target / item
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(original, dest)
    audio = target / "factory/audio"
    clips = sorted(audio.glob("albion*/**/*.wav")) + sorted(audio.glob("hop/heel_*_0[1-4].wav"))
    if not clips:
        raise ValueError("Audio sources not found")
    with ThreadPoolExecutor(max_workers=args.workers) as workers:
        for i, _ in enumerate(workers.map(process, clips), 1):
            if i % 100 == 0:
                print(f"{i}/{len(clips)}", flush=True)
    print(f"Processed {len(clips)} WAV files in {target}")


if __name__ == "__main__":
    main()
