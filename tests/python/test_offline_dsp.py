"""Small numeric and file-format fixtures for the offline audio tools."""
import shutil
import subprocess
import sys
import tempfile
import unittest
import wave
from pathlib import Path

import numpy as np

TOOLS = Path(__file__).resolve().parents[2] / "sound" / "tools"
sys.path.insert(0, str(TOOLS))
import dsp


class OfflineDspTests(unittest.TestCase):
    def test_integrated_oscillator_and_attack(self):
        np.testing.assert_allclose(
            dsp.sine([dsp.SR / 4, 0, dsp.SR / 4, dsp.SR / 4], 4),
            [1, 1, 0, -1], atol=1e-12,
        )
        attack = dsp.env_ad(11, 10 / dsp.SR, 1)
        np.testing.assert_allclose(attack[[0, 5, 10]], [0, 0.5, 1], atol=0.0003)

    def test_filter_and_gain(self):
        t = dsp.tt(441)
        low = np.sin(2 * np.pi * 100 * t)
        high = np.sin(2 * np.pi * 10000 * t)
        np.testing.assert_allclose(dsp.lp(low + high, 1000), low, atol=0.011)
        noise = np.random.default_rng(17).normal(0, 1, (441, 2))
        self.assertAlmostEqual(np.sqrt(np.mean(dsp.finalize_stem(noise) ** 2)), 0.1, places=2)

    def test_panned_impulse_and_delay_wrap(self):
        loop = np.zeros((4, 2))
        dsp.put(loop, np.array([2.0, 4.0]), 3, pan=-1)
        np.testing.assert_array_equal(loop, [[4, 0], [0, 0], [0, 0], [2, 0]])
        delayed = dsp.pingpong(loop, 1 / dsp.SR, 0.5, 1, taps=1)
        np.testing.assert_array_equal(delayed, [[4, 1], [0, 2], [0, 0], [2, 0]])

    def test_wav_format_and_clipping(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "tiny.wav"
            dsp.to_wav(np.array([0, 2, -2]), str(path))
            with wave.open(str(path), "rb") as stream:
                self.assertEqual((stream.getnframes(), stream.getframerate(),
                                  stream.getnchannels(), stream.getsampwidth()), (3, 44100, 1, 2))
                np.testing.assert_array_equal(np.frombuffer(stream.readframes(3), "<i2"),
                                              [0, 32767, -32767])

    @unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "optional audio bake tools")
    def test_ogg_format(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "tiny.ogg"
            dsp.to_ogg(np.zeros((4410, 2)), path)
            probe = subprocess.check_output([
                "ffprobe", "-v", "error", "-show_entries", "stream=sample_rate,channels,duration_ts",
                "-of", "default=noprint_wrappers=1", path,
            ], text=True)
            self.assertEqual(set(probe.splitlines()),
                             {"sample_rate=44100", "channels=2", "duration_ts=4410"})

    def test_invalid_sweeps_fail_at_boundary(self):
        signal = np.zeros(4)
        for curve, bands in [(np.full(4, 400), 5), (np.arange(400, 404), 1),
                             (np.array([400, 600]), 5), (np.array([400, 600, np.nan, 800]), 5)]:
            with self.subTest(curve=curve, bands=bands), self.assertRaisesRegex(ValueError, "sweep"):
                dsp.lp_sweep(signal, curve, bands)

    def test_unknown_music_job_fails_before_creating_bank(self):
        with tempfile.TemporaryDirectory() as tmp:
            tools = Path(tmp) / "tools"
            shutil.copytree(TOOLS, tools, ignore=shutil.ignore_patterns("__pycache__"))
            shutil.copy2(TOOLS.parent / "bank.json", Path(tmp) / "bank.json")
            result = subprocess.run([sys.executable, tools / "music.py", "victroy"],
                                    capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("victroy", result.stderr)
            self.assertFalse((Path(tmp) / "bank").exists())
