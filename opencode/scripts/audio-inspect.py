#!/usr/bin/env python3
"""Inspect an audio file with ffmpeg + numpy and optionally render a spectrogram.

Uses only tools already present on the machine (ffmpeg/ffprobe, numpy,
matplotlib). Writes a single JSON object to stdout so coding agents can read
measurable acoustic features without sending audio outside the host.

Usage:
    audio-inspect.py AUDIO_FILE [--plot PATH] [--max-seconds N] [--text]
"""

from __future__ import annotations

import argparse
import json
import math
import subprocess
import sys
from pathlib import Path
from typing import Any

import numpy as np


class AudioInspectError(Exception):
    """Raised when audio cannot be probed, decoded, or analysed."""


# Krumhansl-Schmuckler major/minor key profiles (C = index 0).
MAJOR_PROFILE = np.array(
    [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88],
    dtype=np.float64,
)
MINOR_PROFILE = np.array(
    [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17],
    dtype=np.float64,
)
NOTE_NAMES = ("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B")
BAND_EDGES_HZ = (0.0, 60.0, 250.0, 2000.0, 6000.0, 20000.0)
BAND_NAMES = ("sub", "bass", "low_mid", "mid_high", "treble")


def run_tool(argv: list[str]) -> bytes:
    """Run an external tool, raising a descriptive error on failure."""
    try:
        result = subprocess.run(argv, capture_output=True, check=False, timeout=120)
    except subprocess.TimeoutExpired as exc:
        raise AudioInspectError(f"{argv[0]} timed out after 120s") from exc
    except OSError as exc:
        raise AudioInspectError(f"cannot execute {argv[0]}: {exc}") from exc
    if result.returncode != 0:
        detail = result.stderr.decode("utf-8", errors="replace").strip()
        raise AudioInspectError(f"{argv[0]} failed ({result.returncode}): {detail}")
    return result.stdout


def probe(path: Path) -> dict[str, Any]:
    """Return duration and first audio stream metadata via ffprobe."""
    raw = run_tool(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration,bit_rate:stream=codec_type,codec_name,sample_rate,channels",
            "-of",
            "json",
            str(path),
        ]
    )
    try:
        info = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise AudioInspectError(f"ffprobe returned invalid JSON: {exc}") from exc

    streams = [
        s for s in info.get("streams", []) if s.get("codec_type") == "audio"
    ]
    if not streams:
        raise AudioInspectError(f"no audio stream found in {path}")
    stream = streams[0]
    fmt = info.get("format", {})
    try:
        duration = float(fmt.get("duration") or stream.get("duration") or 0.0)
        sample_rate = int(stream.get("sample_rate") or 0)
        channels = int(stream.get("channels") or 0)
        bit_rate = int(fmt["bit_rate"]) if fmt.get("bit_rate") else None
    except (TypeError, ValueError) as exc:
        raise AudioInspectError(f"invalid stream metadata from ffprobe: {exc}") from exc
    if sample_rate <= 0 or channels <= 0:
        raise AudioInspectError(f"invalid sample rate or channel count in {path}")
    return {
        "codec": stream.get("codec_name"),
        "sample_rate": sample_rate,
        "channels": channels,
        "duration_seconds": round(duration, 3),
        "bit_rate": bit_rate,
    }


def decode_pcm(
    path: Path, sample_rate: int, max_seconds: float, channels: int
) -> np.ndarray:
    """Decode to stereo float64 PCM (shape Nx2), capped at max_seconds.

    Float32 preserves quiet signal that s16le quantization destroys. Mono is
    duplicated to both channels at unity gain (no -3 dB ffmpeg upmix).
    """
    raw = run_tool(
        [
            "ffmpeg",
            "-v",
            "error",
            "-i",
            str(path),
            "-t",
            str(max_seconds),
            "-ar",
            str(sample_rate),
            "-f",
            "f32le",
            "-",
        ]
    )
    pcm = np.frombuffer(raw, dtype="<f4").astype(np.float64).reshape(-1, channels)
    if pcm.size == 0:
        raise AudioInspectError(f"decoded audio is empty: {path}")
    if channels == 1:
        return np.repeat(pcm, 2, axis=1)
    return pcm[:, :2]


def dbfs(value: float) -> float:
    """Convert a linear amplitude to dBFS, clamped near silence."""
    return round(20.0 * math.log10(max(value, 1e-9)), 2)


def stft(pcm: np.ndarray, sample_rate: int, frame: int = 2048, hop: int = 1024) -> np.ndarray:
    """Magnitude spectrogram of shape (frames, bins)."""
    window = np.hanning(frame).astype(np.float64)
    if pcm.size < frame:
        padded = np.pad(pcm, (0, frame - pcm.size))
        frames = padded[None, :]
    else:
        count = 1 + (pcm.size - frame) // hop
        starts = np.arange(count, dtype=np.int64) * hop
        frames = np.lib.stride_tricks.as_strided(
            pcm,
            shape=(count, frame),
            strides=(pcm.strides[0] * hop, pcm.strides[0]),
        )
    return np.abs(np.fft.rfft(frames * window, axis=1))


def estimate_tempo(spectra: np.ndarray, hop: int, sample_rate: int) -> tuple[float | None, float]:
    """Estimate BPM from spectral-flux onset autocorrelation (60-180 BPM)."""
    log_mag = np.log1p(spectra * 10.0)
    flux = np.sum(np.maximum(0.0, np.diff(log_mag, axis=0)), axis=1)
    if flux.size < 8:
        return None, 0.0
    flux = flux - flux.mean()
    if np.dot(flux, flux) <= 0:
        return None, 0.0
    # Stationary signals (silence, noise, steady tones) have no onset structure.
    if float(np.max(flux)) / (float(np.std(flux)) + 1e-9) < 3.0:
        return None, 0.0

    corr = np.fft.irfft(np.abs(np.fft.rfft(flux)) ** 2, n=2 * flux.size)[: flux.size]
    if corr[0] <= 0:
        return None, 0.0
    fps = sample_rate / hop
    lo = max(2, int(round(fps * 60.0 / 180.0)))
    hi = min(flux.size - 1, int(round(fps * 60.0 / 60.0)))
    if hi <= lo:
        return None, 0.0
    window = corr[lo : hi + 1]
    best_lag = lo + int(np.argmax(window))
    confidence = round(float(corr[best_lag]) / float(corr[0]), 2)
    if confidence < 0.1:
        return None, confidence
    return round(60.0 * fps / best_lag, 1), confidence


def estimate_key(spectra: np.ndarray, sample_rate: int, frame: int = 2048) -> tuple[str | None, float]:
    """Estimate musical key from mean chroma via Krumhansl-Schmuckler correlation."""
    freqs = np.fft.rfftfreq(frame, 1.0 / sample_rate)
    usable = (freqs >= 65.0) & (freqs <= 2000.0)
    freqs = freqs[usable]
    weights = spectra[:, usable]
    if weights.size == 0:
        return None, 0.0
    midi = 69.0 + 12.0 * np.log2(freqs / 440.0)
    pitch_class = np.rint(midi).astype(np.int64) % 12
    chroma = np.zeros(12, dtype=np.float64)
    for pc in range(12):
        chroma[pc] = weights[:, pitch_class == pc].sum()
    if chroma.sum() <= 0:
        return None, 0.0

    def corr(profile: np.ndarray) -> tuple[float, int]:
        best = (-2.0, 0)
        for shift in range(12):
            rotated = np.roll(profile, shift)
            value = float(np.corrcoef(chroma, rotated)[0, 1])
            if not math.isfinite(value):
                value = -2.0
            if value > best[0]:
                best = (value, shift)
        return best

    major_score, major_shift = corr(MAJOR_PROFILE)
    minor_score, minor_shift = corr(MINOR_PROFILE)
    if major_score >= minor_score:
        return f"{NOTE_NAMES[major_shift]} major", round(major_score, 2)
    return f"{NOTE_NAMES[minor_shift]} minor", round(minor_score, 2)


def estimate_pitch_hz(pcm: np.ndarray, sample_rate: int, hop: int = 4096) -> float | None:
    """Median fundamental frequency from frame autocorrelation (60-1000 Hz)."""
    frame = 4096
    if pcm.size < frame:
        return None
    count = 1 + (pcm.size - frame) // hop
    lo_lag = max(1, int(sample_rate / 1000.0))
    hi_lag = min(frame // 2, int(sample_rate / 60.0))
    pitches: list[float] = []
    for i in range(count):
        chunk = pcm[i * hop : i * hop + frame]
        chunk = chunk - chunk.mean()
        rms = math.sqrt(float(np.mean(chunk**2)))
        if rms < 0.01:
            continue
        spectrum = np.fft.rfft(chunk, n=2 * frame)
        autocorr = np.fft.irfft(spectrum * np.conjugate(spectrum))[:hi_lag + 1]
        search = autocorr[lo_lag : hi_lag + 1]
        if search.size == 0:
            continue
        lag = lo_lag + int(np.argmax(search))
        if autocorr[lag] < 0.3 * autocorr[0]:
            continue
        # Monophonic fundamental estimate; harmonic chords can yield a subharmonic.
        pitches.append(sample_rate / lag)
    return round(float(np.median(pitches)), 1) if pitches else None


def spectral_stats(spectra: np.ndarray, freqs: np.ndarray) -> dict[str, Any]:
    """Centroid, 85% rolloff, flatness, and relative band energy."""
    power = spectra**2
    per_frame = power.sum(axis=1)
    valid = per_frame > 0
    if not np.any(valid):
        return {"centroid_hz": None, "rolloff_85_hz": None, "flatness": None, "band_energy_ratio": {}}

    mean_power = power.mean(axis=0)
    total_mean_power = float(mean_power.sum())
    centroid = float(np.average(freqs, weights=mean_power))
    cumulative = np.cumsum(mean_power)
    rolloff = float(freqs[min(len(freqs) - 1, int(np.searchsorted(cumulative, 0.85 * cumulative[-1])))])

    geo = float(np.exp(np.mean(np.log(np.maximum(mean_power, 1e-12)))))
    arith = float(np.mean(mean_power))
    flatness = geo / arith if arith > 0 else 0.0

    bands: dict[str, float] = {}
    for idx, name in enumerate(BAND_NAMES):
        mask = (freqs >= BAND_EDGES_HZ[idx]) & (freqs < BAND_EDGES_HZ[idx + 1])
        bands[name] = (
            round(float(mean_power[mask].sum() / total_mean_power), 4)
            if total_mean_power > 0
            else 0.0
        )
    return {
        "centroid_hz": round(centroid, 1),
        "rolloff_85_hz": round(rolloff, 1),
        "flatness": round(flatness, 4),
        "band_energy_ratio": bands,
    }


def analyse(pcm: np.ndarray, sample_rate: int) -> dict[str, Any]:
    """Compute acoustic features from stereo float PCM (shape Nx2)."""
    frame = 2048
    hop = 1024
    left, right = pcm[:, 0], pcm[:, 1]
    mono = (left + right) / 2.0  # coherent L+R downmix; phase issues are reported separately
    # Mean channel spectra avoid phase cancellation in out-of-phase stereo.
    spectra = 0.5 * (stft(left, sample_rate, frame=frame, hop=hop) +
                     stft(right, sample_rate, frame=frame, hop=hop))
    freqs = np.fft.rfftfreq(frame, 1.0 / sample_rate)
    rms = math.sqrt(float(np.mean(pcm**2)))
    peak = float(np.max(np.abs(pcm)))
    l_rms = math.sqrt(float(np.mean(left**2)))
    r_rms = math.sqrt(float(np.mean(right**2)))
    corr = float(np.corrcoef(left, right)[0, 1]) if l_rms > 0 and r_rms > 0 else 0.0
    if not math.isfinite(corr):
        corr = 0.0
    bpm, tempo_conf = estimate_tempo(spectra, hop, sample_rate)
    key, key_conf = estimate_key(spectra, sample_rate, frame=frame)

    segments = 16
    chunks = np.array_split(pcm, segments, axis=0)
    envelope = [dbfs(math.sqrt(float(np.mean(chunk**2)))) for chunk in chunks]

    zcr = float(np.mean(np.abs(np.diff(np.signbit(mono)))))
    stats = spectral_stats(spectra, freqs)
    stats.update(
        {
            "rms_dbfs": dbfs(rms),
            "peak_dbfs": dbfs(peak),
            "crest_factor_db": round(dbfs(peak) - dbfs(rms), 2),
            "dc_offset": round(float(np.mean(pcm)), 6),
            "clipped_fraction": round(float(np.mean(np.abs(pcm) >= 1.0)), 6),
            "zero_crossing_rate": round(zcr, 4),
            "channel_rms_dbfs": [dbfs(l_rms), dbfs(r_rms)],
            "stereo_correlation": round(corr, 4),
            "tempo_bpm": bpm,
            "tempo_confidence": tempo_conf,
            "key_estimate": key,
            "key_confidence": key_conf,
            "pitch_median_hz": estimate_pitch_hz(mono, sample_rate),
            "rms_envelope_db": envelope,
        }
    )
    return stats


def render_spectrogram(pcm: np.ndarray, sample_rate: int, out_path: Path, label: str) -> None:
    """Save a log-frequency spectrogram PNG for visual inspection."""
    try:
        import matplotlib

        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError as exc:
        raise AudioInspectError(f"--plot requires matplotlib: {exc}") from exc

    frame = 2048
    hop = 1024
    window = np.hanning(frame).astype(np.float64)
    left, right = pcm[:, 0], pcm[:, 1]
    spectra = 0.5 * (stft(left, sample_rate, frame=frame, hop=hop) +
                     stft(right, sample_rate, frame=frame, hop=hop))
    freqs = np.fft.rfftfreq(frame, 1.0 / sample_rate)
    times = (np.arange(spectra.shape[0]) * hop + frame / 2) / sample_rate
    # Magnitude dBFS normalized by coherent window gain (20*log10, not 10*log10).
    db = 20.0 * np.log10(np.maximum(spectra.T / window.sum(), 1e-6))

    fig, ax = plt.subplots(figsize=(11, 5), dpi=120)
    ax.pcolormesh(times, freqs, db, shading="auto", cmap="magma", vmin=-60, vmax=0)
    ax.set_yscale("symlog", linthresh=100)
    ax.set_yticks([60, 250, 1000, 4000, 10000])
    ax.set_yticklabels(["60", "250", "1k", "4k", "10k"])
    ax.set_ylim(30, min(sample_rate / 2, 16000))
    ax.set_xlabel("Time (s)")
    ax.set_ylabel("Frequency (Hz)")
    ax.set_title(f"Spectrogram: {label}")
    fig.colorbar(ax.collections[0], ax=ax, label="dB")
    fig.tight_layout()
    try:
        fig.savefig(out_path)
    except OSError as exc:
        raise AudioInspectError(f"cannot write spectrogram to {out_path}: {exc}") from exc
    finally:
        plt.close(fig)


def format_text(report: dict[str, Any]) -> str:
    """Render a compact human-readable summary of the JSON report."""
    info = report["format"]
    a = report["analysis"]
    lines = [
        f"{report['file']}  {info['duration_seconds']}s  "
        f"{info['codec']} {info['sample_rate']}Hz {info['channels']}ch",
        f"RMS {a['rms_dbfs']} dBFS | peak {a['peak_dbfs']} dBFS | "
        f"crest {a['crest_factor_db']} dB | clipped {a['clipped_fraction']}",
        f"tempo {a['tempo_bpm']} BPM (conf {a['tempo_confidence']}) | "
        f"key {a['key_estimate']} (conf {a['key_confidence']}) | "
        f"pitch {a['pitch_median_hz']} Hz",
        f"centroid {a['centroid_hz']} Hz | rolloff85 {a['rolloff_85_hz']} Hz | "
        f"flatness {a['flatness']} | stereo corr {a['stereo_correlation']} | "
        f"ZCR {a['zero_crossing_rate']}",
        "bands " + " ".join(f"{k}={v}" for k, v in a["band_energy_ratio"].items()),
    ]
    if report.get("plot"):
        lines.append(f"spectrogram: {report['plot']}")
    if report.get("warnings"):
        lines.append("warnings: " + "; ".join(report["warnings"]))
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("audio_file", type=Path, help="Audio file to inspect")
    parser.add_argument("--plot", type=Path, help="Write a spectrogram PNG to this path")
    parser.add_argument(
        "--max-seconds",
        type=float,
        default=600.0,
        help="Analyse at most this many seconds (default: 600)",
    )
    parser.add_argument(
        "--sample-rate",
        type=int,
        default=22050,
        help="Internal mono analysis rate in Hz (default: 22050)",
    )
    parser.add_argument("--text", action="store_true", help="Print a text summary instead of JSON")
    args = parser.parse_args(argv)

    if args.max_seconds <= 0:
        parser.error("--max-seconds must be positive")
    if args.sample_rate < 2000 or args.sample_rate > 192000:
        parser.error("--sample-rate must be between 2000 and 192000")

    try:
        if not args.audio_file.is_file():
            raise AudioInspectError(f"audio file not found: {args.audio_file}")
        fmt = probe(args.audio_file)
        pcm = decode_pcm(args.audio_file, args.sample_rate, args.max_seconds, fmt["channels"])
        warnings: list[str] = []
        if fmt["duration_seconds"] > args.max_seconds:
            warnings.append(f"analysed first {args.max_seconds}s of {fmt['duration_seconds']}s")
        analysis = analyse(pcm, args.sample_rate)
        plot_path: str | None = None
        if args.plot:
            render_spectrogram(pcm, args.sample_rate, args.plot, args.audio_file.name)
            plot_path = str(args.plot)
        report = {
            "file": str(args.audio_file),
            "format": fmt,
            "analysis": analysis,
            "plot": plot_path,
            "warnings": warnings,
        }
    except AudioInspectError as exc:
        print(f"audio-inspect: {exc}", file=sys.stderr)
        return 1

    print(format_text(report) if args.text else json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
