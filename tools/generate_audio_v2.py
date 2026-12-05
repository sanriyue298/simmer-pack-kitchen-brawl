#!/usr/bin/env python3
"""
Simmer Pack 2.0 (Kitchen Brawl) — M4 Procedural Acoustic Audio Generator
Generates 100% original, CC0-1.0 commercial-safe WAV audio assets into game/assets/audio/:
  - bgm_prep.wav   : Warm French Patisserie Waltz (F Major, 3/4, 114 BPM, 16 bars, seamless loop)
  - bgm_battle.wav : Beat-locked Upbeat Bistro Rush Variation (exact same length & chord grid)
  - 15 tactile foley & musical SFX (44.1 kHz stereo 16-bit PCM)
"""

from __future__ import annotations

import math
import os
import wave
from pathlib import Path
import numpy as np

BGM_SR = 32000
SFX_SR = 44100
BPM = 114.0
BEATS_PER_BAR = 3
TOTAL_BARS = 16
TOTAL_BEATS = BEATS_PER_BAR * TOTAL_BARS  # 48 beats
BEAT_SEC = 60.0 / BPM
LOOP_SEC = TOTAL_BEATS * BEAT_SEC  # 25.26315789 s
LOOP_SAMPLES = int(round(LOOP_SEC * BGM_SR))

ROOT_DIR = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT_DIR / "game" / "assets" / "audio"

RNG = np.random.default_rng(20260401)


def midi_to_hz(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def write_wav_stereo(path: Path, stereo: np.ndarray, sr: int) -> dict[str, float]:
    """Write float32/64 stereo array [-1, 1] to 16-bit PCM WAV and return QC metrics."""
    assert stereo.ndim == 2 and stereo.shape[1] == 2
    peak = float(np.max(np.abs(stereo)))
    rms = float(np.sqrt(np.mean(stereo * stereo)))
    edge_diff = float(np.max(np.abs(stereo[0] - stereo[-1])))
    clipped = np.clip(stereo, -0.98, 0.98)
    pcm = np.round(clipped * 32767.0).astype("<i2")

    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())

    return {
        "frames": float(stereo.shape[0]),
        "duration": float(stereo.shape[0]) / float(sr),
        "peak": peak,
        "peak_db": 20.0 * math.log10(max(1e-6, peak)),
        "rms_db": 20.0 * math.log10(max(1e-6, rms)),
        "edge_diff": edge_diff,
    }


def add_circular(buf: np.ndarray, start_idx: int, sig: np.ndarray, gain_l: float, gain_r: float) -> None:
    """Mix mono signal into stereo loop buffer with circular wrap-around for seamless looping."""
    n = buf.shape[0]
    m = sig.shape[0]
    if m == 0:
        return
    idx = (start_idx + np.arange(m)) % n
    if m <= n:
        buf[idx, 0] += sig * gain_l
        buf[idx, 1] += sig * gain_r
    else:
        np.add.at(buf[:, 0], idx, sig * gain_l)
        np.add.at(buf[:, 1], idx, sig * gain_r)


def add_linear(buf: np.ndarray, start_idx: int, sig: np.ndarray, gain_l: float, gain_r: float) -> None:
    """Mix mono signal into non-looping stereo buffer."""
    n = buf.shape[0]
    if start_idx >= n or sig.shape[0] == 0:
        return
    end_idx = min(n, start_idx + sig.shape[0])
    seg = sig[: end_idx - start_idx]
    buf[start_idx:end_idx, 0] += seg * gain_l
    buf[start_idx:end_idx, 1] += seg * gain_r


def pan_gains(pan: float) -> tuple[float, float]:
    """Equal-power stereo panning (-1.0 left .. +1.0 right)."""
    angle = (max(-1.0, min(1.0, pan)) + 1.0) * 0.25 * math.pi
    return math.cos(angle), math.sin(angle)


def one_pole_lowpass(x: np.ndarray, cutoff_hz: float, sr: int) -> np.ndarray:
    """Simple smooth 1-pole lowpass via FFT spectral rolloff (zero phase distortion & fast)."""
    n = x.shape[0]
    freqs = np.fft.rfftfreq(n, d=1.0 / sr)
    h = 1.0 / np.sqrt(1.0 + (freqs / max(20.0, cutoff_hz)) ** 2)
    return np.fft.irfft(np.fft.rfft(x) * h, n=n)


def bandpass_fft(x: np.ndarray, low_hz: float, high_hz: float, sr: int) -> np.ndarray:
    n = x.shape[0]
    freqs = np.fft.rfftfreq(n, d=1.0 / sr)
    hp = (freqs / max(20.0, low_hz)) ** 2 / (1.0 + (freqs / max(20.0, low_hz)) ** 2)
    lp = 1.0 / (1.0 + (freqs / max(low_hz + 20.0, high_hz)) ** 2)
    return np.fft.irfft(np.fft.rfft(x) * hp * lp, n=n)


def circular_stereo_reverb(stereo: np.ndarray, sr: int, wet: float = 0.22) -> np.ndarray:
    """Circular wrap-around multi-tap stereo room reverb (100% seamless loop guaranteed)."""
    left = stereo[:, 0]
    right = stereo[:, 1]
    rev_l = np.zeros_like(left)
    rev_r = np.zeros_like(right)

    taps = [
        (0.023, 0.34, 0.14),
        (0.037, 0.16, 0.32),
        (0.059, 0.26, 0.12),
        (0.083, 0.11, 0.25),
        (0.119, 0.20, 0.10),
        (0.167, 0.09, 0.18),
        (0.229, 0.14, 0.08),
        (0.307, 0.07, 0.12),
        (0.419, 0.09, 0.06),
    ]
    for delay_s, gl, gr in taps:
        d = int(round(delay_s * sr))
        rev_l += np.roll(left, d) * gl + np.roll(right, d + 17) * (gr * 0.45)
        rev_r += np.roll(right, d + 11) * gr + np.roll(left, d + 29) * (gl * 0.45)

    # Warm wooden bakery room absorption (roll off harsh highs on reverb tail)
    rev_l = one_pole_lowpass(rev_l, 2600.0, sr)
    rev_r = one_pole_lowpass(rev_r, 2400.0, sr)

    out = stereo.copy()
    out[:, 0] = left * (1.0 - wet * 0.25) + rev_l * wet
    out[:, 1] = right * (1.0 - wet * 0.25) + rev_r * wet
    return out


def master_bgm_loop(stereo: np.ndarray, sr: int, target_peak: float = 0.82) -> np.ndarray:
    """Warm mastering: DC removal, soft tape saturation, gentle headroom, exact seamless loop check."""
    out = stereo.copy()
    # Remove DC offset
    out[:, 0] -= np.mean(out[:, 0])
    out[:, 1] -= np.mean(out[:, 1])

    # Gentle warm analog glue saturation
    peak0 = float(np.max(np.abs(out)))
    if peak0 > 1e-6:
        out = out / peak0
    out = np.tanh(out * 1.25) / math.tanh(1.25)

    # Smooth circular low-shelf warmth & air control (zero-phase FFT preserves circular continuity!)
    n = out.shape[0]
    freqs = np.fft.rfftfreq(n, d=1.0 / sr)
    tilt = 1.0 + 0.14 * np.exp(-((freqs - 180.0) / 140.0) ** 2) - 0.12 / (1.0 + (7500.0 / np.maximum(1.0, freqs)) ** 2)
    for ch in range(2):
        out[:, ch] = np.fft.irfft(np.fft.rfft(out[:, ch]) * tilt, n=n)

    # Normalize to target peak (-1.7 dBFS)
    peak = float(np.max(np.abs(out)))
    if peak > 1e-6:
        out *= target_peak / peak

    # Micro 64-sample circular smoothing across loop seam just in case of floating-point edge step
    seam = 64
    diff = out[0] - out[-1]
    if float(np.max(np.abs(diff))) > 1e-4:
        w = np.linspace(0.5, 0.0, seam)[:, None]
        out[:seam] -= diff * w
        out[-seam:] += diff * w[::-1]

    return out


# =============================================================================
# Acoustic Instrument Synthesizers (BGM)
# =============================================================================


def synth_felt_piano(midi: float, dur: float, vel: float = 0.7, sr: int = BGM_SR) -> np.ndarray:
    """Warm felt upright / Rhodes-like acoustic bakery piano."""
    tail = 0.45
    n = int(round((dur + tail) * sr))
    t = np.arange(n, dtype=np.float64) / sr
    f0 = midi_to_hz(midi)

    # Soft hammer attack + natural wooden piano decay
    atk = 1.0 - np.exp(-t / 0.012)
    rel_start = dur
    rel_env = np.where(t <= rel_start, np.exp(-t * 1.35), np.exp(-rel_start * 1.35) * np.exp(-(t - rel_start) * 6.5))

    sig = (
        1.00 * np.sin(2.0 * math.pi * f0 * t)
        + 0.42 * np.sin(2.0 * math.pi * (f0 * 2.0005) * t + 0.2) * np.exp(-t * 2.4)
        + 0.18 * np.sin(2.0 * math.pi * (f0 * 3.0018) * t + 0.7) * np.exp(-t * 4.5)
        + 0.07 * np.sin(2.0 * math.pi * (f0 * 4.004) * t) * np.exp(-t * 7.5)
    )
    # Subtle felt hammer thump
    thump = np.sin(2.0 * math.pi * (f0 * 0.5) * t) * np.exp(-t * 42.0) * 0.10
    return (sig * atk * rel_env + thump) * vel * 0.22


def synth_accordion(midi: float, dur: float, vel: float = 0.75, bright: float = 0.0, sr: int = BGM_SR) -> np.ndarray:
    """Warm Parisian musette accordion (gentle dual-reed detuning + natural breath vibrato)."""
    tail = 0.18
    n = int(round((dur + tail) * sr))
    t = np.arange(n, dtype=np.float64) / sr
    f0 = midi_to_hz(midi)

    # Natural vibrato ramping in gently
    vib_depth = 0.0042 * np.clip((t - 0.12) / 0.25, 0.0, 1.0)
    vib_phase = 2.0 * math.pi * 5.2 * t
    inst_phase = 2.0 * math.pi * f0 * (t + vib_depth * (1.0 - np.cos(vib_phase)) / (2.0 * math.pi * 5.2))

    # Classic French musette gentle reed chorus (+5 cents / -4 cents)
    p1 = inst_phase * (2.0 ** (4.5 / 1200.0))
    p2 = inst_phase * (2.0 ** (-3.8 / 1200.0))

    # Warm woodwind/reed harmonic recipe (rich mid warmth, soft highs)
    b = 0.35 + 0.45 * bright
    reed1 = (
        1.00 * np.sin(p1)
        + 0.52 * np.sin(2.0 * p1)
        + (0.34 + 0.12 * b) * np.sin(3.0 * p1)
        + 0.18 * np.sin(4.0 * p1)
        + (0.11 + 0.09 * b) * np.sin(5.0 * p1)
        + 0.05 * b * np.sin(6.0 * p1)
    )
    reed2 = (
        0.72 * np.sin(p2 + 0.5)
        + 0.36 * np.sin(2.0 * p2 + 0.3)
        + 0.20 * np.sin(3.0 * p2 + 0.8)
    )
    raw = (reed1 + reed2) * 0.55

    # Breath envelope
    atk_t = 0.022 if bright > 0.3 else 0.040
    atk = 1.0 - np.exp(-t / atk_t)
    # Gentle sustain expression swell
    swell = 0.90 + 0.10 * np.sin(2.0 * math.pi * 4.8 * t) * np.clip(t / 0.25, 0.0, 1.0)
    rel = np.where(t <= dur, 1.0, np.exp(-(t - dur) / 0.055))
    return raw * atk * swell * rel * vel * 0.165


def synth_upright_bass(midi: float, dur: float, vel: float = 0.8, sr: int = BGM_SR) -> np.ndarray:
    """Warm plucked acoustic double bass with subtle woody finger-attack pitch bend."""
    tail = 0.22
    n = int(round((dur + tail) * sr))
    t = np.arange(n, dtype=np.float64) / sr
    f0 = midi_to_hz(midi)

    # Tiny upward finger pluck pitch settle
    pitch_mult = 1.0 + 0.045 * np.exp(-t / 0.018)
    phase = 2.0 * math.pi * f0 * np.cumsum(pitch_mult) / sr

    sig = (
        1.00 * np.sin(phase) * np.exp(-t * 2.1)
        + 0.45 * np.sin(2.0 * phase + 0.3) * np.exp(-t * 4.2)
        + 0.14 * np.sin(3.0 * phase) * np.exp(-t * 8.0)
    )
    atk = 1.0 - np.exp(-t / 0.008)
    rel = np.where(t <= dur, 1.0, np.exp(-(t - dur) / 0.06))
    return sig * atk * rel * vel * 0.30


def synth_nylon_guitar(midi: float, dur: float, vel: float = 0.6, sr: int = BGM_SR) -> np.ndarray:
    """Warm plucked nylon string acoustic guitar."""
    n = int(round((dur + 0.35) * sr))
    t = np.arange(n, dtype=np.float64) / sr
    f0 = midi_to_hz(midi)
    atk = 1.0 - np.exp(-t / 0.004)
    sig = (
        1.00 * np.sin(2.0 * math.pi * f0 * t) * np.exp(-t * 3.1)
        + 0.55 * np.sin(2.0 * math.pi * 2.0 * f0 * t + 0.4) * np.exp(-t * 5.2)
        + 0.25 * np.sin(2.0 * math.pi * 3.0 * f0 * t + 0.9) * np.exp(-t * 8.8)
        + 0.10 * np.sin(2.0 * math.pi * 4.0 * f0 * t) * np.exp(-t * 14.0)
    )
    return sig * atk * vel * 0.15


def synth_marimba(midi: float, dur: float, vel: float = 0.7, sr: int = BGM_SR) -> np.ndarray:
    """Rosewood marimba / kitchen xylophone (fundamental + 4x harmonic + woody mallet tap)."""
    n = int(round((dur + 0.28) * sr))
    t = np.arange(n, dtype=np.float64) / sr
    f0 = midi_to_hz(midi)
    atk = 1.0 - np.exp(-t / 0.0025)
    sig = (
        1.00 * np.sin(2.0 * math.pi * f0 * t) * np.exp(-t * 7.2)
        + 0.28 * np.sin(2.0 * math.pi * (f0 * 3.98) * t + 0.2) * np.exp(-t * 24.0)
        + 0.08 * np.sin(2.0 * math.pi * (f0 * 9.2) * t) * np.exp(-t * 55.0)
    )
    return sig * atk * vel * 0.20


def synth_celesta(midi: float, dur: float, vel: float = 0.55, sr: int = BGM_SR) -> np.ndarray:
    """Sparkling bakery celesta / music-box bell."""
    n = int(round((dur + 0.65) * sr))
    t = np.arange(n, dtype=np.float64) / sr
    f0 = midi_to_hz(midi)
    atk = 1.0 - np.exp(-t / 0.003)
    sig = (
        1.00 * np.sin(2.0 * math.pi * f0 * t) * np.exp(-t * 3.2)
        + 0.26 * np.sin(2.0 * math.pi * (f0 * 2.0) * t) * np.exp(-t * 5.8)
        + 0.14 * np.sin(2.0 * math.pi * (f0 * 3.01) * t) * np.exp(-t * 9.5)
        + 0.06 * np.sin(2.0 * math.pi * (f0 * 5.4) * t) * np.exp(-t * 18.0)
    )
    return sig * atk * vel * 0.15


def synth_brush(vel: float = 0.35, dur: float = 0.11, sr: int = BGM_SR) -> np.ndarray:
    """Soft jazz wire-brush sweep on snare head."""
    n = int(round(dur * sr))
    t = np.arange(n, dtype=np.float64) / sr
    noise = RNG.standard_normal(n)
    env = (1.0 - np.exp(-t / 0.012)) * np.exp(-t / (dur * 0.38))
    filt = bandpass_fft(noise * env, 2400.0, 8200.0, sr)
    return filt * vel * 0.11


def synth_soft_kick(vel: float = 0.55, sr: int = BGM_SR) -> np.ndarray:
    """Warm acoustic cajon / soft café bass drum."""
    n = int(round(0.18 * sr))
    t = np.arange(n, dtype=np.float64) / sr
    freq = 54.0 + 72.0 * np.exp(-t / 0.022)
    phase = 2.0 * math.pi * np.cumsum(freq) / sr
    body = np.sin(phase) * np.exp(-t * 17.0)
    click = np.sin(2.0 * math.pi * 220.0 * t) * np.exp(-t * 85.0) * 0.22
    return (body + click) * vel * 0.36


def synth_woodblock(pitch_hz: float = 820.0, vel: float = 0.45, sr: int = BGM_SR) -> np.ndarray:
    """Crisp hollow wooden kitchen block / castanet."""
    n = int(round(0.08 * sr))
    t = np.arange(n, dtype=np.float64) / sr
    sig = (
        1.00 * np.sin(2.0 * math.pi * pitch_hz * t) * np.exp(-t * 52.0)
        + 0.45 * np.sin(2.0 * math.pi * (pitch_hz * 1.48) * t) * np.exp(-t * 78.0)
        + 0.20 * np.sin(2.0 * math.pi * (pitch_hz * 2.62) * t) * np.exp(-t * 110.0)
    )
    return sig * vel * 0.19


# =============================================================================
# 16-Bar French Patisserie Score (Shared Chord & Motif Grid for Prep & Battle!)
# =============================================================================

# Each bar: (bass_midi, [chord_midis]) in F Major (3/4 Parisian waltz)
CHORDS_16 = [
    # Bars 1-4 (A): Fmaj7 -> Dm7 -> Gm7 -> C9
    (41, [57, 60, 64, 65]),  # Fmaj7 (A3 C4 E4 F4)
    (50, [57, 60, 62, 65]),  # Dm7
    (43, [58, 62, 65, 67]),  # Gm7
    (48, [58, 62, 64, 67]),  # C9
    # Bars 5-8 (A'): Am7 -> D7 -> Gm7 -> C13
    (45, [57, 60, 64, 67]),  # Am7
    (50, [57, 60, 62, 66]),  # D7
    (43, [58, 62, 65, 67]),  # Gm7
    (48, [58, 64, 67, 69]),  # C13
    # Bars 9-12 (B - sunlit Parisian bridge!): Bbmaj7 -> Am7 -> Gm7 -> C9
    (46, [58, 62, 65, 69]),  # Bbmaj7
    (45, [57, 60, 64, 67]),  # Am7
    (43, [58, 62, 65, 67]),  # Gm7
    (48, [58, 62, 64, 67]),  # C9
    # Bars 13-16 (C - cheerful turnaround back to bar 1): Fmaj7 -> D7 -> Gm7 -> C9
    (41, [57, 60, 64, 65]),  # Fmaj7
    (50, [57, 60, 62, 66]),  # D7
    (43, [58, 62, 65, 67]),  # Gm7
    (48, [58, 62, 64, 67]),  # C9
]

# Charming Parisian bakery waltz melody: list of (beat_offset, midi_note, duration_beats, velocity)
MELODY_NOTES = [
    # Bar 1 (Fmaj7): warm rising greeting
    (0.0, 72, 1.0, 0.85),   # C5
    (1.0, 74, 0.5, 0.75),   # D5
    (1.5, 76, 0.5, 0.80),   # E5
    (2.0, 77, 1.0, 0.90),   # F5
    # Bar 2 (Dm7): lyrical turn
    (3.0, 76, 1.0, 0.82),   # E5
    (4.0, 74, 1.0, 0.78),   # D5
    (5.0, 72, 1.0, 0.76),   # C5
    # Bar 3 (Gm7): bouncy bakery hop
    (6.0, 74, 1.5, 0.86),   # D5
    (7.5, 72, 0.5, 0.72),   # C5
    (8.0, 70, 1.0, 0.80),   # Bb4
    # Bar 4 (C9): cozy cadence sigh
    (9.0, 69, 1.0, 0.78),   # A4
    (10.0, 67, 1.5, 0.80),  # G4
    (11.5, 69, 0.5, 0.70),  # A4 pickup
    # Bar 5 (Am7): smiling response
    (12.0, 72, 1.0, 0.85),  # C5
    (13.0, 76, 1.0, 0.88),  # E5
    (14.0, 79, 1.0, 0.92),  # G5
    # Bar 6 (D7): playful French chromatic sparkle!
    (15.0, 78, 1.0, 0.88),  # F#5
    (16.0, 76, 0.5, 0.78),  # E5
    (16.5, 74, 0.5, 0.76),  # D5
    (17.0, 72, 1.0, 0.80),  # C5
    # Bar 7 (Gm7)
    (18.0, 74, 1.5, 0.86),  # D5
    (19.5, 76, 0.5, 0.78),  # E5
    (20.0, 74, 1.0, 0.80),  # D5
    # Bar 8 (C13): open question pause
    (21.0, 72, 2.0, 0.84),  # C5
    (23.0, 74, 0.5, 0.70),  # D5 pickup
    (23.5, 76, 0.5, 0.74),  # E5
    # Bar 9 (Bbmaj7 - B section bright sunlit lift!)
    (24.0, 77, 1.5, 0.92),  # F5
    (25.5, 76, 0.5, 0.80),  # E5
    (26.0, 74, 1.0, 0.84),  # D5
    # Bar 10 (Am7)
    (27.0, 76, 1.5, 0.88),  # E5
    (28.5, 74, 0.5, 0.76),  # D5
    (29.0, 72, 1.0, 0.80),  # C5
    # Bar 11 (Gm7)
    (30.0, 74, 1.0, 0.85),  # D5
    (31.0, 77, 1.0, 0.88),  # F5
    (32.0, 76, 0.5, 0.80),  # E5
    (32.5, 74, 0.5, 0.78),  # D5
    # Bar 12 (C9)
    (33.0, 72, 2.0, 0.82),  # C5
    (35.0, 69, 1.0, 0.74),  # A4
    # Bar 13 (Fmaj7 - C section joyful home run!)
    (36.0, 72, 1.0, 0.86),  # C5
    (37.0, 77, 1.0, 0.90),  # F5
    (38.0, 81, 1.0, 0.94),  # A5
    # Bar 14 (D7)
    (39.0, 79, 0.5, 0.84),  # G5
    (39.5, 78, 0.5, 0.82),  # F#5
    (40.0, 79, 1.0, 0.86),  # G5
    (41.0, 74, 1.0, 0.80),  # D5
    # Bar 15 (Gm7)
    (42.0, 76, 1.0, 0.85),  # E5
    (43.0, 74, 1.0, 0.82),  # D5
    (44.0, 72, 0.5, 0.78),  # C5
    (44.5, 70, 0.5, 0.76),  # Bb4
    # Bar 16 (C9 -> seamless lead-in back to Bar 1 C5!)
    (45.0, 69, 1.0, 0.82),  # A4
    (46.0, 67, 1.0, 0.80),  # G4
    (47.0, 70, 0.5, 0.74),  # Bb4
    (47.5, 71, 0.5, 0.76),  # B4 chromatic lead into C5!
]


def render_bgm_prep() -> np.ndarray:
    """Warm, cozy French Patisserie waltz for Prep & Shop phase."""
    buf = np.zeros((LOOP_SAMPLES, 2), dtype=np.float64)

    for bar_idx, (bass_m, chord) in enumerate(CHORDS_16):
        b0 = bar_idx * BEATS_PER_BAR
        next_bass = CHORDS_16[(bar_idx + 1) % TOTAL_BARS][0]

        # 1. Upright bass on beat 1 + soft fifth/walk on beat 3
        s1 = int(round(b0 * BEAT_SEC * BGM_SR))
        gl, gr = pan_gains(-0.08)
        add_circular(buf, s1, synth_upright_bass(bass_m, BEAT_SEC * 1.65, 0.88), gl, gr)

        walk_m = bass_m + 7 if (bar_idx % 2 == 0) else (next_bass - 2 if next_bass > 42 else next_bass + 2)
        s3 = int(round((b0 + 2.0) * BEAT_SEC * BGM_SR))
        add_circular(buf, s3, synth_upright_bass(walk_m, BEAT_SEC * 0.85, 0.58), gl, gr)

        # 2. Warm felt piano waltz chords (soft roll on beat 1, gentle comp on beats 2 & 3)
        pl, pr = pan_gains(-0.28)
        for ci, m in enumerate(chord):
            # Subtle rolled arpeggio on beat 1
            st_roll = int(round((b0 * BEAT_SEC + ci * 0.018) * BGM_SR))
            add_circular(buf, st_roll, synth_felt_piano(m, BEAT_SEC * 1.8, 0.44), pl, pr)
            # Soft waltz "pah-pah" on beats 2 and 3
            st2 = int(round((b0 + 1.0) * BEAT_SEC * BGM_SR))
            st3 = int(round((b0 + 2.0) * BEAT_SEC * BGM_SR))
            add_circular(buf, st2, synth_felt_piano(m, BEAT_SEC * 0.55, 0.32), pl, pr)
            add_circular(buf, st3, synth_felt_piano(m, BEAT_SEC * 0.48, 0.27), pl, pr)

        # 3. Delicate nylon guitar arpeggio counter-texture (right-panned)
        nl, nr = pan_gains(0.36)
        arp = [chord[0], chord[1], chord[2], chord[3], chord[2], chord[1]]
        for step_i, m in enumerate(arp):
            st = int(round((b0 + step_i * 0.5) * BEAT_SEC * BGM_SR))
            add_circular(buf, st, synth_nylon_guitar(m + 12, BEAT_SEC * 0.75, 0.34 if step_i % 2 == 0 else 0.24), nl, nr)

        # 4. Soft jazz brush sweeps on beats 2 and 3
        bl, br = pan_gains(0.18)
        add_circular(buf, int(round((b0 + 1.0) * BEAT_SEC * BGM_SR)), synth_brush(0.32, 0.13), bl, br)
        add_circular(buf, int(round((b0 + 2.0) * BEAT_SEC * BGM_SR)), synth_brush(0.24, 0.11), bl, br)

    # 5. Expressive Parisian accordion melody + celesta sparkle in B section
    al, ar = pan_gains(0.10)
    cl, cr = pan_gains(-0.22)
    for beat_off, midi, dur_b, vel in MELODY_NOTES:
        st = int(round(beat_off * BEAT_SEC * BGM_SR))
        dur_s = max(0.12, dur_b * BEAT_SEC * 0.94)
        add_circular(buf, st, synth_accordion(midi, dur_s, vel * 0.78, bright=0.10), al, ar)
        # Gentle celesta twinkle on phrase peaks & B-section
        if beat_off >= 24.0 and beat_off < 36.0:
            add_circular(buf, st, synth_celesta(midi + 12, dur_s, vel * 0.44), cl, cr)
        elif beat_off in (0.0, 12.0, 36.0, 38.0):
            add_circular(buf, st, synth_celesta(midi + 12, dur_s, vel * 0.34), cl, cr)

    buf = circular_stereo_reverb(buf, BGM_SR, wet=0.25)
    return master_bgm_loop(buf, BGM_SR, target_peak=0.80)


def render_bgm_battle() -> np.ndarray:
    """Beat-locked upbeat Kitchen Brawl Bistro Swing variation (exact same length & chord grid!)."""
    buf = np.zeros((LOOP_SAMPLES, 2), dtype=np.float64)

    for bar_idx, (bass_m, chord) in enumerate(CHORDS_16):
        b0 = bar_idx * BEATS_PER_BAR
        next_bass = CHORDS_16[(bar_idx + 1) % TOTAL_BARS][0]

        # 1. Driving bouncy upright bass (every beat!) + soft cajon kick
        bl, br = pan_gains(-0.06)
        bass_line = [
            (0.0, bass_m, 0.96),
            (1.0, bass_m + 7, 0.74),
            (1.5, bass_m + 12, 0.56),
            (2.0, bass_m + 5 if bar_idx % 2 == 0 else bass_m + 7, 0.78),
            (2.5, next_bass - 1 if next_bass > bass_m else next_bass + 1, 0.64),
        ]
        for boff, bm, bv in bass_line:
            st = int(round((b0 + boff) * BEAT_SEC * BGM_SR))
            add_circular(buf, st, synth_upright_bass(bm, BEAT_SEC * 0.55, bv), bl, br)

        # Warm cajon kick on beat 1 & energetic pickup on 2.5 every other bar
        kl, kr = pan_gains(0.0)
        add_circular(buf, int(round(b0 * BEAT_SEC * BGM_SR)), synth_soft_kick(0.70), kl, kr)
        if bar_idx % 2 == 1:
            add_circular(buf, int(round((b0 + 2.5) * BEAT_SEC * BGM_SR)), synth_soft_kick(0.46), kl, kr)

        # 2. Lively gypsy-bistro staccato piano/guitar "la pompe" comping on every half-beat
        pl, pr = pan_gains(-0.32)
        gl, gr = pan_gains(0.38)
        for beat_i in range(3):
            st_on = int(round((b0 + beat_i) * BEAT_SEC * BGM_SR))
            st_off = int(round((b0 + beat_i + 0.5) * BEAT_SEC * BGM_SR))
            for m in chord:
                add_circular(buf, st_on, synth_felt_piano(m, BEAT_SEC * 0.30, 0.34 if beat_i == 0 else 0.42), pl, pr)
                add_circular(buf, st_off, synth_nylon_guitar(m + 12, BEAT_SEC * 0.25, 0.28), gl, gr)

        # 3. Kitchen percussion: brisk snare brushes + playful woodblock/castanet groove!
        sh_l, sh_r = pan_gains(0.24)
        wb_l, wb_r = pan_gains(-0.36)
        for half_i in range(6):
            st = int(round((b0 + half_i * 0.5) * BEAT_SEC * BGM_SR))
            acc = 0.54 if half_i in (2, 4) else 0.28
            add_circular(buf, st, synth_brush(acc, 0.085), sh_l, sh_r)
        add_circular(buf, int(round((b0 + 0.5) * BEAT_SEC * BGM_SR)), synth_woodblock(790.0, 0.44), wb_l, wb_r)
        add_circular(buf, int(round((b0 + 1.5) * BEAT_SEC * BGM_SR)), synth_woodblock(1040.0, 0.52), wb_l, wb_r)
        add_circular(buf, int(round((b0 + 2.5) * BEAT_SEC * BGM_SR)), synth_woodblock(910.0, 0.40), wb_l, wb_r)

        # 4. Energetic rosewood marimba rhythmic counter-arpeggio
        ml, mr = pan_gains(0.30)
        m_notes = [chord[1] + 12, chord[2] + 12, chord[3] + 12, chord[2] + 12, chord[3] + 12, chord[1] + 12]
        for step_i, m in enumerate(m_notes):
            st = int(round((b0 + step_i * 0.5) * BEAT_SEC * BGM_SR))
            add_circular(buf, st, synth_marimba(m, BEAT_SEC * 0.35, 0.44 if step_i % 2 == 0 else 0.32), ml, mr)

    # 5. Bright energetic accordion lead + crisp marimba/celesta doubling
    al, ar = pan_gains(-0.10)
    dl, dr = pan_gains(0.22)
    for beat_off, midi, dur_b, vel in MELODY_NOTES:
        st = int(round(beat_off * BEAT_SEC * BGM_SR))
        dur_s = max(0.10, dur_b * BEAT_SEC * 0.82)
        add_circular(buf, st, synth_accordion(midi, dur_s, vel * 0.88, bright=0.85), al, ar)
        add_circular(buf, st, synth_marimba(midi, dur_s * 0.7, vel * 0.62), dl, dr)
        add_circular(buf, st, synth_celesta(midi + 12, dur_s * 0.85, vel * 0.46), dl, dr)

    buf = circular_stereo_reverb(buf, BGM_SR, wet=0.18)
    return master_bgm_loop(buf, BGM_SR, target_peak=0.84)


# =============================================================================
# Tactile Foley & Musical SFX Synthesizers (44.1 kHz Stereo)
# =============================================================================


def make_sfx_wood_place() -> np.ndarray:
    """Warm hollow wooden bento block settling into wooden tray."""
    dur = 0.20
    n = int(dur * SFX_SR)
    t = np.arange(n, dtype=np.float64) / SFX_SR
    buf = np.zeros((n, 2), dtype=np.float64)

    # Primary hollow maple resonance + crisp knock
    body = (
        0.90 * np.sin(2.0 * math.pi * (245.0 + 55.0 * np.exp(-t / 0.012)) * t) * np.exp(-t * 36.0)
        + 0.55 * np.sin(2.0 * math.pi * 535.0 * t + 0.3) * np.exp(-t * 58.0)
        + 0.28 * np.sin(2.0 * math.pi * 1180.0 * t) * np.exp(-t * 115.0)
    )
    knock = bandpass_fft(RNG.standard_normal(n) * np.exp(-t * 170.0), 400.0, 2600.0, SFX_SR) * 0.55
    # Subtle micro double-settle 24ms later
    settle_t = np.maximum(0.0, t - 0.024)
    settle = np.where(t >= 0.024, np.sin(2.0 * math.pi * 310.0 * settle_t) * np.exp(-settle_t * 68.0) * 0.28, 0.0)

    mono = (body + knock + settle) * (1.0 - np.exp(-t / 0.0015))
    buf[:, 0] = mono * 0.96
    buf[:, 1] = np.roll(mono, 6) * 0.98
    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.85


def make_sfx_rotate_click() -> np.ndarray:
    """Crisp tactile wooden rotation click-clack (咔哒)."""
    dur = 0.11
    n = int(dur * SFX_SR)
    t = np.arange(n, dtype=np.float64) / SFX_SR
    buf = np.zeros((n, 2), dtype=np.float64)

    # First snap ("咔")
    c1 = (
        0.85 * np.sin(2.0 * math.pi * 1150.0 * t) * np.exp(-t * 120.0)
        + 0.45 * np.sin(2.0 * math.pi * 2450.0 * t) * np.exp(-t * 160.0)
        + bandpass_fft(RNG.standard_normal(n) * np.exp(-t * 240.0), 1200.0, 5200.0, SFX_SR) * 0.40
    )
    # Second detent ("哒") 26ms later, slightly higher
    t2 = np.maximum(0.0, t - 0.026)
    c2 = np.where(
        t >= 0.026,
        (
            0.70 * np.sin(2.0 * math.pi * 1580.0 * t2) * np.exp(-t2 * 135.0)
            + 0.35 * np.sin(2.0 * math.pi * 3100.0 * t2) * np.exp(-t2 * 190.0)
        ),
        0.0,
    )
    buf[:, 0] = c1 * 0.95 + c2 * 0.78
    buf[:, 1] = c1 * 0.82 + c2 * 0.98
    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.80


def make_sfx_fusion_link() -> np.ndarray:
    """Pulling golden fusion line (拉金线叮咚) — sparkling celesta/bell major-5th chime."""
    dur = 0.72
    n = int(dur * SFX_SR)
    buf = np.zeros((n, 2), dtype=np.float64)

    # Ding (C6) -> Dong (G6) + subtle E7 sparkle
    notes = [(0.0, 84, 0.90, -0.18), (0.095, 91, 1.00, 0.20), (0.175, 96, 0.48, 0.0)]
    for onset, midi, vel, pan in notes:
        st = int(onset * SFX_SR)
        rem = dur - onset
        tn = np.arange(int(rem * SFX_SR), dtype=np.float64) / SFX_SR
        f = midi_to_hz(midi)
        sig = (
            1.00 * np.sin(2.0 * math.pi * f * tn) * np.exp(-tn * 5.2)
            + 0.36 * np.sin(2.0 * math.pi * (f * 2.0) * tn) * np.exp(-tn * 9.0)
            + 0.16 * np.sin(2.0 * math.pi * (f * 3.004) * tn) * np.exp(-tn * 14.0)
        ) * (1.0 - np.exp(-tn / 0.002)) * vel
        gl, gr = pan_gains(pan)
        add_linear(buf, st, sig, gl, gr)

    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.84


def make_sfx_fusion_legend() -> np.ndarray:
    """Legendary fusion golden gong + harp/celesta glissando + radiant chord bloom (传说融合金鸣)."""
    dur = 1.45
    n = int(dur * SFX_SR)
    t = np.arange(n, dtype=np.float64) / SFX_SR
    buf = np.zeros((n, 2), dtype=np.float64)

    # 1. Warm golden temple/kitchen gong bloom (F3 fundamental + shimmering inharmonic partials)
    f_g = midi_to_hz(53)
    gong = (
        0.95 * np.sin(2.0 * math.pi * f_g * t) * np.exp(-t * 2.2)
        + 0.65 * np.sin(2.0 * math.pi * (f_g * 2.0) * t + 0.2) * np.exp(-t * 2.8)
        + 0.42 * np.sin(2.0 * math.pi * (f_g * 2.99) * t) * np.exp(-t * 3.8)
        + 0.28 * np.sin(2.0 * math.pi * (f_g * 4.24) * t) * np.exp(-t * 5.2)
        + 0.20 * np.sin(2.0 * math.pi * (f_g * 5.86) * t) * np.exp(-t * 7.0)
    ) * (1.0 - np.exp(-t / 0.008))
    buf[:, 0] += gong * 0.55
    buf[:, 1] += gong * 0.55

    # 2. Ascending Fmaj9 sparkling harp/celesta glissando
    gliss = [65, 69, 72, 76, 79, 81, 84, 88, 89]
    for i, midi in enumerate(gliss):
        onset = 0.04 + i * 0.052
        st = int(onset * SFX_SR)
        tn = np.arange(max(1, n - st), dtype=np.float64) / SFX_SR
        f = midi_to_hz(midi)
        bell = (
            1.00 * np.sin(2.0 * math.pi * f * tn) * np.exp(-tn * 3.4)
            + 0.34 * np.sin(2.0 * math.pi * 2.0 * f * tn) * np.exp(-tn * 6.5)
            + 0.14 * np.sin(2.0 * math.pi * 3.01 * f * tn) * np.exp(-tn * 11.0)
        ) * (1.0 - np.exp(-tn / 0.002)) * (0.45 + 0.04 * i)
        pan = -0.55 + (i / max(1, len(gliss) - 1)) * 1.10
        gl, gr = pan_gains(pan)
        add_linear(buf, st, bell, gl, gr)

    # 3. Subtle golden shimmer air
    shimmer = bandpass_fft(RNG.standard_normal(n), 4500.0, 10500.0, SFX_SR) * np.exp(-((t - 0.35) / 0.32) ** 2) * 0.12
    buf[:, 0] += shimmer
    buf[:, 1] += np.roll(shimmer, 41)
    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.88


def make_sfx_combo_hit() -> np.ndarray:
    """Clean, juicy C5 rosewood-marimba + culinary pop hit (pitched along pentatonic scale in engine!)."""
    dur = 0.19
    n = int(dur * SFX_SR)
    t = np.arange(n, dtype=np.float64) / SFX_SR
    f0 = midi_to_hz(72)  # C5 reference

    # Tiny upward playful pitch pop (8ms) + crisp rosewood marimba body
    freq = f0 * (1.0 + 0.08 * np.exp(-t / 0.006))
    phase = 2.0 * math.pi * np.cumsum(freq) / SFX_SR
    sig = (
        1.00 * np.sin(phase) * np.exp(-t * 16.0)
        + 0.36 * np.sin(2.0 * phase + 0.2) * np.exp(-t * 26.0)
        + 0.22 * np.sin(3.98 * phase) * np.exp(-t * 48.0)
        + 0.18 * np.sin(2.0 * math.pi * 165.0 * t) * np.exp(-t * 62.0)
    ) * (1.0 - np.exp(-t / 0.0015))
    buf = np.stack([sig, np.roll(sig, 5)], axis=1)
    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.84


def make_sfx_crit_hammer() -> np.ndarray:
    """Heavy juicy CRIT hammer impact (暴击重锤) — sub punch + golden sizzle + triumphant ring!"""
    dur = 0.42
    n = int(dur * SFX_SR)
    t = np.arange(n, dtype=np.float64) / SFX_SR
    buf = np.zeros((n, 2), dtype=np.float64)

    # 1. Punchy sub-bass hammer drop (130Hz -> 48Hz)
    sub_f = 48.0 + 95.0 * np.exp(-t / 0.028)
    sub_p = 2.0 * math.pi * np.cumsum(sub_f) / SFX_SR
    sub = np.sin(sub_p) * np.exp(-t * 11.5) * 1.10

    # 2. Crisp impact transient crunch
    crunch = bandpass_fft(RNG.standard_normal(n) * np.exp(-t * 58.0), 700.0, 5200.0, SFX_SR) * 0.55

    # 3. Golden power-fifth bell flash (F5 + C6 + F6)
    chime = (
        0.55 * np.sin(2.0 * math.pi * midi_to_hz(77) * t) * np.exp(-t * 7.8)
        + 0.48 * np.sin(2.0 * math.pi * midi_to_hz(84) * t) * np.exp(-t * 9.5)
        + 0.32 * np.sin(2.0 * math.pi * midi_to_hz(89) * t) * np.exp(-t * 12.0)
    ) * (1.0 - np.exp(-t / 0.002))

    buf[:, 0] = sub + crunch * 0.95 + chime * 0.85
    buf[:, 1] = sub + np.roll(crunch, 13) * 0.95 + np.roll(chime, 9) * 0.95
    buf = np.tanh(buf * 1.35)
    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.90


def make_sfx_customer_warn() -> np.ndarray:
    """Picky customer counterattack alert (食客反击警示) — urgent warm muted-brass/marimba double-pulse."""
    dur = 0.30
    n = int(dur * SFX_SR)
    buf = np.zeros((n, 2), dtype=np.float64)

    for idx, (onset, midi) in enumerate([(0.0, 75), (0.115, 72)]):  # Eb5 -> C5 warning!
        st = int(onset * SFX_SR)
        tn = np.arange(int(0.14 * SFX_SR), dtype=np.float64) / SFX_SR
        f = midi_to_hz(midi)
        pulse = (
            1.00 * np.sin(2.0 * math.pi * f * tn)
            + 0.55 * np.sin(2.0 * math.pi * 2.0 * f * tn)
            + 0.32 * np.sin(2.0 * math.pi * 3.0 * f * tn)
        ) * (1.0 - np.exp(-tn / 0.004)) * np.exp(-tn * 22.0)
        gl, gr = pan_gains(0.25 if idx == 0 else -0.15)
        add_linear(buf, st, pulse, gl, gr)

    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.80


def make_sfx_shield_block() -> np.ndarray:
    """Cushioned sugar-dome shield block clang."""
    dur = 0.24
    n = int(dur * SFX_SR)
    t = np.arange(n, dtype=np.float64) / SFX_SR
    sig = (
        0.90 * np.sin(2.0 * math.pi * 660.0 * t) * np.exp(-t * 16.0)
        + 0.55 * np.sin(2.0 * math.pi * 1320.0 * t) * np.exp(-t * 24.0)
        + 0.35 * np.sin(2.0 * math.pi * 2180.0 * t) * np.exp(-t * 34.0)
        + 0.30 * np.sin(2.0 * math.pi * 240.0 * t) * np.exp(-t * 42.0)
    ) * (1.0 - np.exp(-t / 0.002))
    buf = np.stack([sig, np.roll(sig, 8)], axis=1)
    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.80


def make_sfx_shield_break() -> np.ndarray:
    """Crystalline picky-shield shatter burst."""
    dur = 0.42
    n = int(dur * SFX_SR)
    t = np.arange(n, dtype=np.float64) / SFX_SR
    buf = np.zeros((n, 2), dtype=np.float64)

    crack = bandpass_fft(RNG.standard_normal(n) * np.exp(-t * 28.0), 1800.0, 9000.0, SFX_SR) * 0.65
    buf[:, 0] += crack
    buf[:, 1] += np.roll(crack, 19)

    shards = [(0.0, 1760.0, -0.4), (0.03, 2349.0, 0.35), (0.065, 1396.0, -0.2), (0.10, 2793.0, 0.45), (0.14, 3135.0, 0.0)]
    for onset, hz, pan in shards:
        st = int(onset * SFX_SR)
        tn = np.arange(max(1, n - st), dtype=np.float64) / SFX_SR
        s = (np.sin(2.0 * math.pi * hz * tn) + 0.4 * np.sin(2.0 * math.pi * hz * 1.52 * tn)) * np.exp(-tn * 18.0)
        gl, gr = pan_gains(pan)
        add_linear(buf, st, s * 0.5, gl, gr)

    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.84


def make_sfx_coin() -> np.ndarray:
    """Sparkling multi-coin jingle (金币哗啦)."""
    dur = 0.44
    n = int(dur * SFX_SR)
    buf = np.zeros((n, 2), dtype=np.float64)

    clinks = [
        (0.000, 1975.5, 0.90, -0.35),  # B6
        (0.055, 2637.0, 1.00, 0.25),   # E7
        (0.115, 2349.3, 0.72, -0.10),  # D7
        (0.165, 3135.9, 0.80, 0.35),   # G7
    ]
    for onset, f, vel, pan in clinks:
        st = int(onset * SFX_SR)
        tn = np.arange(max(1, n - st), dtype=np.float64) / SFX_SR
        coin = (
            1.00 * np.sin(2.0 * math.pi * f * tn) * np.exp(-tn * 14.0)
            + 0.48 * np.sin(2.0 * math.pi * (f * 2.02) * tn) * np.exp(-tn * 22.0)
            + 0.24 * np.sin(2.0 * math.pi * (f * 3.17) * tn) * np.exp(-tn * 36.0)
        ) * (1.0 - np.exp(-tn / 0.0012)) * vel
        gl, gr = pan_gains(pan)
        add_linear(buf, st, coin, gl, gr)

    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.80


def make_sfx_victory() -> np.ndarray:
    """Joyful French bistro stage-clear fanfare (过关欢呼)."""
    dur = 1.35
    n = int(dur * SFX_SR)
    buf = np.zeros((n, 2), dtype=np.float64)

    # Celebratory F-major arpeggio + joyful final Fmaj9 chord!
    arp = [
        (0.00, 65, 0.16, 0.78, -0.25),  # F4
        (0.10, 69, 0.16, 0.82, -0.10),  # A4
        (0.20, 72, 0.16, 0.86, 0.10),   # C5
        (0.30, 77, 0.26, 0.92, 0.25),   # F5
        (0.46, 76, 0.13, 0.84, 0.05),   # E5
        (0.57, 77, 0.75, 1.00, 0.00),   # F5!
    ]
    for onset, midi, ndur, vel, pan in arp:
        st = int(onset * SFX_SR)
        sig = synth_accordion(midi, ndur, vel, bright=0.65, sr=SFX_SR)
        bel = synth_celesta(midi + 12, ndur, vel * 0.72, sr=SFX_SR)
        gl, gr = pan_gains(pan)
        add_linear(buf, st, sig, gl, gr)
        add_linear(buf, st, bel, gr, gl)

    # Final sparkling Fmaj9 chord bloom at 0.57s
    chord_st = int(0.57 * SFX_SR)
    for ci, m in enumerate([65, 69, 72, 76, 79, 81]):
        gl, gr = pan_gains(-0.45 + ci * 0.18)
        add_linear(buf, chord_st + ci * 420, synth_celesta(m, 0.72, 0.55, sr=SFX_SR), gl, gr)

    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.86


def make_sfx_defeat() -> np.ndarray:
    """Gentle warm setback cadence (heart lost — encouraging, never harsh)."""
    dur = 0.95
    n = int(dur * SFX_SR)
    buf = np.zeros((n, 2), dtype=np.float64)

    seq = [(0.00, 72, 0.24, 0.75), (0.22, 70, 0.24, 0.70), (0.44, 67, 0.45, 0.68)]
    for onset, midi, ndur, vel in seq:
        st = int(onset * SFX_SR)
        sig = synth_felt_piano(midi, ndur, vel * 1.4, sr=SFX_SR) + synth_felt_piano(midi - 12, ndur, vel * 0.9, sr=SFX_SR)
        add_linear(buf, st, sig, 0.85, 0.85)

    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.78


def make_sfx_pouch_expand() -> np.ndarray:
    """Satisfying bento-box wooden latch + bright expansion chime (拼袋扩容)."""
    dur = 0.34
    n = int(dur * SFX_SR)
    buf = np.zeros((n, 2), dtype=np.float64)

    # Quick wood slide/snap + uplifting 2-note marimba pop
    add_linear(buf, 0, make_sfx_wood_place()[:, 0] * 0.85, 0.9, 0.9)
    for onset, midi, pan in [(0.055, 77, -0.22), (0.125, 84, 0.22)]:
        st = int(onset * SFX_SR)
        add_linear(buf, st, synth_marimba(midi, 0.18, 0.95, sr=SFX_SR), *pan_gains(pan))

    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.84


def make_sfx_ui_click() -> np.ndarray:
    """Subtle, warm cream-wood UI button tap."""
    dur = 0.065
    n = int(dur * SFX_SR)
    t = np.arange(n, dtype=np.float64) / SFX_SR
    sig = (
        0.90 * np.sin(2.0 * math.pi * 920.0 * t) * np.exp(-t * 145.0)
        + 0.35 * np.sin(2.0 * math.pi * 1840.0 * t) * np.exp(-t * 210.0)
    ) * (1.0 - np.exp(-t / 0.001))
    buf = np.stack([sig, sig], axis=1)
    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.70


def make_sfx_error() -> np.ndarray:
    """Soft muffled wooden double-thud for insufficient gold / invalid drop."""
    dur = 0.22
    n = int(dur * SFX_SR)
    buf = np.zeros((n, 2), dtype=np.float64)
    for onset, hz in [(0.0, 210.0), (0.085, 168.0)]:
        st = int(onset * SFX_SR)
        tn = np.arange(int(0.11 * SFX_SR), dtype=np.float64) / SFX_SR
        thud = (
            np.sin(2.0 * math.pi * hz * tn) * np.exp(-tn * 36.0)
            + 0.32 * np.sin(2.0 * math.pi * (hz * 1.5) * tn) * np.exp(-tn * 58.0)
        ) * (1.0 - np.exp(-tn / 0.002))
        add_linear(buf, st, thud, 0.9, 0.9)
    return buf / max(1e-6, float(np.max(np.abs(buf)))) * 0.78


def main() -> None:
    print(f"Generating M4 audio assets into: {OUT_DIR}")
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    bgm_specs = [
        ("bgm_prep.wav", render_bgm_prep),
        ("bgm_battle.wav", render_bgm_battle),
    ]
    for filename, fn in bgm_specs:
        audio = fn()
        info = write_wav_stereo(OUT_DIR / filename, audio, BGM_SR)
        print(
            f"  [BGM] {filename:18s} | {info['duration']:6.3f}s | {int(info['frames'])} frames"
            f" | peak {info['peak_db']:6.2f} dBFS | rms {info['rms_db']:6.2f} dBFS | seam_diff {info['edge_diff']:.6f}"
        )
        assert info["peak"] <= 0.95, f"{filename} peak too high: {info['peak']}"
        assert info["edge_diff"] < 0.015, f"{filename} seam click risk: {info['edge_diff']}"

    sfx_specs = [
        ("sfx_wood_place.wav", make_sfx_wood_place),
        ("sfx_rotate_click.wav", make_sfx_rotate_click),
        ("sfx_fusion_link.wav", make_sfx_fusion_link),
        ("sfx_fusion_legend.wav", make_sfx_fusion_legend),
        ("sfx_combo_hit.wav", make_sfx_combo_hit),
        ("sfx_crit_hammer.wav", make_sfx_crit_hammer),
        ("sfx_customer_warn.wav", make_sfx_customer_warn),
        ("sfx_shield_block.wav", make_sfx_shield_block),
        ("sfx_shield_break.wav", make_sfx_shield_break),
        ("sfx_coin.wav", make_sfx_coin),
        ("sfx_victory.wav", make_sfx_victory),
        ("sfx_defeat.wav", make_sfx_defeat),
        ("sfx_pouch_expand.wav", make_sfx_pouch_expand),
        ("sfx_ui_click.wav", make_sfx_ui_click),
        ("sfx_error.wav", make_sfx_error),
    ]
    for filename, fn in sfx_specs:
        audio = fn()
        info = write_wav_stereo(OUT_DIR / filename, audio, SFX_SR)
        print(
            f"  [SFX] {filename:22s} | {info['duration']:5.3f}s"
            f" | peak {info['peak_db']:6.2f} dBFS | rms {info['rms_db']:6.2f} dBFS"
        )
        assert info["peak"] <= 0.96, f"{filename} peak too high: {info['peak']}"

    print("All 17 M4 audio WAV assets generated and verified cleanly!")


if __name__ == "__main__":
    main()
