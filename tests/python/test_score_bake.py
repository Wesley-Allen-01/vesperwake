"""Characterize generated bank inventory and encoder input formats."""
from pathlib import Path
import runpy
import sys
import tempfile
import unittest
from unittest.mock import patch
import wave

TOOLS = Path(__file__).resolve().parents[2] / "sound" / "tools"
sys.path.insert(0, str(TOOLS))

import dsp


class ScoreBakeTests(unittest.TestCase):
    def test_music_jobs_emit_the_expected_inventory_and_shapes(self):
        emitted = {}

        def encode(samples, path, quality):
            emitted[Path(path).stem] = samples.shape

        with patch.object(dsp, "to_ogg", encode), patch.object(sys, "argv", ["music.py"]):
            runpy.run_path(str(TOOLS / "music.py"), run_name="__main__")
        long_loop = (30 * dsp.SR, 2)
        loop = (15 * dsp.SR, 2)
        self.assertEqual(emitted, {
            "pad": long_loop, "air": long_loop, "bells": loop, "pulse": loop,
            "drums": loop, "bass": (15 * dsp.SR,), "arp": loop, "strings": loop,
            "brass": loop, "boss_drone": loop, "boss_choir": loop, "boss_drums": loop,
            "victory": (12 * dsp.SR, 2), "defeat": (10 * dsp.SR, 2),
        })

    def test_sfx_jobs_emit_the_expected_mono_wavs(self):
        write_wav = dsp.to_wav
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory)

            def encode(samples, path):
                write_wav(samples, str(output / Path(path).name))

            with patch.object(dsp, "to_wav", encode):
                runpy.run_path(str(TOOLS / "sfx.py"), run_name="__main__")

            expected = {
                f"sfx_{cue}_{i}.wav"
                for cue, count in {"shot": 3, "enemy_shot": 3, "hit": 3, "kill": 3, "damage": 2}.items()
                for i in range(count)
            }
            expected.update(f"sfx_{cue}.wav" for cue in ("boost", "evolve", "boss", "launch", "ui"))
            self.assertEqual({p.name for p in output.iterdir()}, expected)
            for path in output.iterdir():
                with wave.open(str(path)) as stream:
                    self.assertEqual(stream.getframerate(), dsp.SR)
                    self.assertEqual(stream.getnchannels(), 1)
                    self.assertGreater(stream.getnframes(), dsp.SR // 20)
