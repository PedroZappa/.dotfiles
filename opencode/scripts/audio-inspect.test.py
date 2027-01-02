#!/usr/bin/env python3
"""Deterministic tests for audio-inspect.py using ffmpeg-generated fixtures."""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("audio-inspect.py")


def make_audio(path: Path, source: str) -> None:
    command = [
        "ffmpeg",
        "-v",
        "error",
        "-y",
        "-f",
        "lavfi",
        "-i",
        source,
        "-ac",
        "1",
        "-ar",
        "22050",
        str(path),
    ]
    result = subprocess.run(command, capture_output=True, check=False)
    if result.returncode != 0:
        raise RuntimeError(result.stderr.decode("utf-8", errors="replace"))


def run_inspect(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        capture_output=True,
        text=True,
        check=False,
    )


class AudioInspectTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory(prefix="opencode-audio-inspect-")
        self.dir = Path(self.tmp.name)

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def test_sine_440_features(self) -> None:
        wav = self.dir / "sine440.wav"
        make_audio(wav, "sine=frequency=440:duration=3,volume=7")
        result = run_inspect(str(wav))
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        a = report["analysis"]
        self.assertAlmostEqual(a["pitch_median_hz"], 440.0, delta=5.0)
        self.assertAlmostEqual(a["rms_dbfs"], -4.15, delta=0.5)
        self.assertEqual(a["clipped_fraction"], 0.0)
        self.assertEqual(len(a["rms_envelope_db"]), 16)
        self.assertGreater(a["band_energy_ratio"]["low_mid"], 0.9)
        self.assertEqual(report["warnings"], [])

    def test_noise_has_higher_flatness_and_centroid(self) -> None:
        sine = self.dir / "sine.wav"
        noise = self.dir / "noise.wav"
        make_audio(sine, "sine=frequency=440:duration=3")
        make_audio(noise, "anoisesrc=d=3:c=white")
        s = json.loads(run_inspect(str(sine)).stdout)["analysis"]
        n = json.loads(run_inspect(str(noise)).stdout)["analysis"]
        self.assertGreater(n["flatness"] * 5, s["flatness"])
        self.assertGreater(n["centroid_hz"], s["centroid_hz"] + 1000)

    def test_plot_writes_png(self) -> None:
        wav = self.dir / "sine.wav"
        make_audio(wav, "sine=frequency=220:duration=2")
        plot = self.dir / "spectrogram.png"
        result = run_inspect(str(wav), "--plot", str(plot))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["plot"], str(plot))
        self.assertEqual(plot.read_bytes()[:8], b"\x89PNG\r\n\x1a\n")

    def test_truncation_warning(self) -> None:
        wav = self.dir / "long.wav"
        make_audio(wav, "sine=frequency=440:duration=3")
        result = run_inspect(str(wav), "--max-seconds", "1")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["format"]["duration_seconds"], 3.0)
        self.assertTrue(any("first 1.0s" in w for w in report["warnings"]))

    def test_text_output(self) -> None:
        wav = self.dir / "sine.wav"
        make_audio(wav, "sine=frequency=440:duration=2")
        result = run_inspect(str(wav), "--text")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("RMS", result.stdout)
        self.assertIn("tempo", result.stdout)
        with self.assertRaises(json.JSONDecodeError):
            json.loads(result.stdout)

    def test_missing_file_fails_loudly(self) -> None:
        result = run_inspect(str(self.dir / "does-not-exist.wav"))
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertIn("not found", result.stderr)


    def test_quiet_tone_keeps_spectral_accuracy(self) -> None:
        wav = self.dir / "quiet.wav"
        subprocess.run(
            [
                "ffmpeg", "-v", "error", "-y", "-f", "lavfi",
                "-i", "sine=frequency=440:duration=3,volume=0.00009",
                "-ac", "1", "-ar", "22050", "-c:a", "pcm_f32le", str(wav),
            ],
            check=True,
        )
        a = json.loads(run_inspect(str(wav)).stdout)["analysis"]
        self.assertAlmostEqual(a["centroid_hz"], 440.0, delta=5.0)
        self.assertLess(a["rms_dbfs"], -80.0)
        self.assertEqual(a["flatness"], 0.0)

    def test_out_of_phase_stereo_is_not_silent(self) -> None:
        import math
        import struct
        import wave

        wav = self.dir / "phase.wav"
        with wave.open(str(wav), "wb") as out:
            out.setnchannels(2)
            out.setsampwidth(2)
            out.setframerate(22050)
            frames = bytearray()
            for i in range(22050 * 2):
                v = int(0.5 * math.sin(2 * math.pi * 440 * i / 22050) * 32767)
                frames += struct.pack("<hh", v, -v)
            out.writeframes(frames)
        a = json.loads(run_inspect(str(wav)).stdout)["analysis"]
        self.assertAlmostEqual(a["stereo_correlation"], -1.0, delta=0.01)
        self.assertGreater(a["rms_dbfs"], -20.0)
        self.assertAlmostEqual(a["centroid_hz"], 440.0, delta=5.0)


if __name__ == "__main__":
    unittest.main()
