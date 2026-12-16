"""Seed tests for sound/tools (numpy DSP kit and SFX synth). Free and headless.

Run from the project root: python3 -m unittest discover -s tests/python -v
Needs numpy. Importing the tools has no side effects; the bake itself writes
into sound/bank and is not run here.
"""
import os
import sys
import unittest

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "sound", "tools"))

import dsp  # noqa: E402
import sfx  # noqa: E402


class DspTests(unittest.TestCase):
    def test_mtof_anchors(self):
        self.assertAlmostEqual(float(dsp.mtof(69)), 440.0)
        self.assertAlmostEqual(float(dsp.mtof(81)), 880.0)
        self.assertAlmostEqual(float(dsp.mtof(57)), 220.0)

    def test_sine_has_requested_length_and_unit_peak(self):
        x = dsp.sine(440.0, dsp.SR)
        self.assertEqual(x.shape, (dsp.SR,))
        self.assertLessEqual(float(np.abs(x).max()), 1.0 + 1e-9)
        self.assertGreater(float(np.abs(x).max()), 0.99)

    def test_low_pass_removes_high_frequencies(self):
        n = dsp.SR
        low = dsp.sine(100.0, n)
        high = dsp.sine(10000.0, n)
        keep = np.sqrt(np.mean(dsp.lp(low, 1000.0) ** 2))
        cut = np.sqrt(np.mean(dsp.lp(high, 1000.0) ** 2))
        self.assertGreater(keep, 0.65)
        self.assertLess(cut, 0.02)

    def test_smooth_is_clamped_and_monotonic(self):
        x = dsp.smooth(np.linspace(-1.0, 2.0, 301))
        self.assertEqual(float(x[0]), 0.0)
        self.assertEqual(float(x[-1]), 1.0)
        self.assertTrue(bool(np.all(np.diff(x) >= -1e-12)))


class SfxTests(unittest.TestCase):
    def test_every_voice_is_finite_and_within_headroom(self):
        voices = {
            "shot": sfx.shot(0),
            "enemy_shot": sfx.enemy_shot(0),
            "hit": sfx.hit(0),
            "kill": sfx.kill(0),
            "ui": sfx.ui(),
        }
        for name, x in voices.items():
            with self.subTest(voice=name):
                self.assertTrue(bool(np.all(np.isfinite(x))))
                self.assertGreater(len(x), dsp.SR // 20)
                self.assertLessEqual(float(np.abs(x).max()), 0.9)

    def test_fin_fades_to_silence(self):
        x = sfx.fin(np.random.default_rng(1).standard_normal(dsp.SR))
        self.assertLess(abs(float(x[-1])), 0.01)
        self.assertLess(abs(float(x[0])), 0.01)


if __name__ == "__main__":
    unittest.main()
