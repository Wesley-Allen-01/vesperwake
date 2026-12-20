"""Characterize generated bank inventory and encoder input formats."""
import io
from pathlib import Path
import runpy
import sys
import tempfile
import unittest
from unittest.mock import patch
import wave

TOOLS = Path(__file__).resolve().parents[2] / "sound" / "tools"
sys.path.insert(0, str(TOOLS))

import bank
import dsp


def bake_music(**overrides):
    """Run music.py against a patched manifest and return {filename: sample shape}."""
    emitted = {}

    def encode(samples, path, quality):
        emitted[Path(path).name] = samples.shape

    with patch.dict(bank.BANK, overrides), patch.object(dsp, "to_ogg", encode), \
            patch.object(sys, "argv", ["music.py"]):
        runpy.run_path(str(TOOLS / "music.py"), run_name="__main__")
    return emitted


def bake_sfx(cues=None):
    """Run sfx.py against a patched manifest and return {filename: wav bytes}."""
    write_wav = dsp.to_wav
    with tempfile.TemporaryDirectory() as directory:
        output = Path(directory)

        def encode(samples, path):
            write_wav(samples, str(output / Path(path).name))

        overrides = {} if cues is None else {"cues": cues}
        with patch.dict(bank.BANK, overrides), patch.object(dsp, "to_wav", encode):
            runpy.run_path(str(TOOLS / "sfx.py"), run_name="__main__")
        return {p.name: p.read_bytes() for p in output.iterdir()}


class ScoreBakeTests(unittest.TestCase):
    def test_music_jobs_emit_the_expected_inventory_and_shapes(self):
        long_loop = (30 * dsp.SR, 2)
        loop = (15 * dsp.SR, 2)
        self.assertEqual(bake_music(), {
            "pad.ogg": long_loop, "air.ogg": long_loop, "bells.ogg": loop, "pulse.ogg": loop,
            "drums.ogg": loop, "bass.ogg": (15 * dsp.SR,), "arp.ogg": loop, "strings.ogg": loop,
            "brass.ogg": loop, "boss_drone.ogg": loop, "boss_choir.ogg": loop,
            "boss_drums.ogg": loop,
            "victory.ogg": (12 * dsp.SR, 2), "defeat.ogg": (10 * dsp.SR, 2),
        })

    def test_manifest_tempo_sets_the_stem_lengths(self):
        # 8 bars at 120 BPM last 16 s, so loops grow from 15 s to 16 s and pads to 32 s.
        emitted = bake_music(bpm=120)
        self.assertEqual(emitted["pad.ogg"], (32 * dsp.SR, 2))
        self.assertEqual(emitted["bells.ogg"], (16 * dsp.SR, 2))
        self.assertEqual(emitted["bass.ogg"], (16 * dsp.SR,))

    def test_manifest_renames_stems_and_stingers(self):
        stems = {name: f"stem_{name}_v2.ogg" for name in bank.BANK["stems"]}
        stingers = {name: f"sting_{name}.ogg" for name in bank.BANK["stingers"]}
        emitted = bake_music(stems=stems, stingers=stingers)
        self.assertEqual(set(emitted), set(stems.values()) | set(stingers.values()))

    def test_sfx_jobs_emit_the_expected_mono_wavs(self):
        files = bake_sfx()
        expected = {
            f"sfx_{cue}_{i}.wav"
            for cue, count in {"shot": 3, "enemy_shot": 3, "hit": 3, "kill": 3, "damage": 2}.items()
            for i in range(count)
        }
        expected.update(f"sfx_{cue}.wav" for cue in ("boost", "evolve", "boss", "launch", "ui"))
        self.assertEqual(set(files), expected)
        for data in files.values():
            with wave.open(io.BytesIO(data)) as stream:
                self.assertEqual(stream.getframerate(), dsp.SR)
                self.assertEqual(stream.getnchannels(), 1)
                self.assertGreater(stream.getnframes(), dsp.SR // 20)

    def test_manifest_renames_and_trims_sfx_variants(self):
        cues = {cue: list(files) for cue, files in bank.BANK["cues"].items()}
        cues["shot"] = ["fire_a.wav", "fire_b.wav"]
        cues["ui"] = ["click.wav"]
        self.assertEqual(set(bake_sfx(cues)), {
            "fire_a.wav", "fire_b.wav", "click.wav",
            *cues["enemy_shot"], *cues["hit"], *cues["kill"], *cues["damage"],
            *cues["boost"], *cues["evolve"], *cues["boss"], *cues["launch"],
        })

    def test_unsupported_variant_counts_fail_with_a_clear_error(self):
        cues = {cue: list(files) for cue, files in bank.BANK["cues"].items()}
        cues["shot"] = [f"shot_{i}.wav" for i in range(4)]
        with self.assertRaisesRegex(ValueError, "cue 'shot'.*at most 3"):
            bake_sfx(cues)
        cues = {cue: list(files) for cue, files in bank.BANK["cues"].items()}
        cues["boss"] = ["boss_a.wav", "boss_b.wav"]
        with self.assertRaisesRegex(ValueError, "cue 'boss'.*exactly 1"):
            bake_sfx(cues)
        cues = {cue: list(files) for cue, files in bank.BANK["cues"].items()}
        cues["hit"] = []
        with self.assertRaisesRegex(ValueError, "cue 'hit'.*at least 1"):
            bake_sfx(cues)
