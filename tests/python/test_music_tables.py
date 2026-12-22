"""The chord progressions drive every stem that follows them, and the choir uses its whole rotation."""
import dataclasses
import sys
import unittest
from pathlib import Path
from unittest import mock

import numpy as np

TOOLS = Path(__file__).resolve().parents[2] / "sound" / "tools"
sys.path.insert(0, str(TOOLS))
import music


class MusicTableTests(unittest.TestCase):
    def test_each_chord_carries_its_own_root_and_length(self):
        self.assertEqual([chord.bars for chord in music.PROGRESSION], [2, 2, 2, 2])
        self.assertEqual(len(music.chords_by_bar()), 8)
        self.assertEqual([bar for bar, _ in music.chord_starts(music.BOSS_PROGRESSION)], [0, 2, 4, 6])

    def test_editing_a_chord_moves_the_bass_and_the_drone_with_it(self):
        edited = list(music.PROGRESSION)
        edited[1] = dataclasses.replace(edited[1], root=edited[1].root + 5)
        bar = music.at(2)
        before = music.stem_bass()
        with mock.patch.object(music, "PROGRESSION", tuple(edited)):
            after = music.stem_bass()
        # Filters smear a little across the boundary, so compare the size of the change, not exact bytes.
        untouched = np.abs(before[:bar - 4000] - after[:bar - 4000]).max()
        moved = np.abs(before[bar:music.at(4)] - after[bar:music.at(4)]).max()
        self.assertGreater(moved, 20 * untouched)
        boss = list(music.BOSS_PROGRESSION)
        boss[1] = dataclasses.replace(boss[1], root=boss[1].root + 5)
        before = music.stem_boss_drone()
        with mock.patch.object(music, "BOSS_PROGRESSION", tuple(boss)):
            after = music.stem_boss_drone()
        self.assertFalse(np.array_equal(before[bar:music.at(4)], after[bar:music.at(4)]))

    def test_choir_rotation_uses_every_declared_vowel(self):
        used = []
        def spy(m, dur, vowel, seed=0):
            used.append(vowel)
            return np.zeros(int(dur * music.SR))

        with mock.patch.object(music, "formant_voice", spy), mock.patch.object(music, "reverb", lambda b, *a: b):
            music.stem_boss_choir()
        self.assertEqual({id(v) for v in used}, {id(v) for v in music.VOWELS})

    def test_stinger_table_is_closed(self):
        self.assertEqual(set(music.STINGERS), {"victory", "defeat"})
        with self.assertRaisesRegex(ValueError, "unknown stinger"):
            music.stinger("victroy")


if __name__ == "__main__":
    unittest.main()
