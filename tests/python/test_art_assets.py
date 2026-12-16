"""Seed checks for the generated art. Free and headless.

Run from the project root: python3 -m unittest discover -s tests/python -v
Needs Pillow. The generators (art/brand/build_icon.py, art/cosmos/source/panelling.py)
write straight into the repository on import, so these tests inspect the committed
outputs instead of re-running them.
"""
import os
import unittest

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


class ArtAssetTests(unittest.TestCase):
    def test_icon_is_1024_rgba_with_transparent_corners(self):
        with Image.open(os.path.join(ROOT, "art", "brand", "vesperwake_icon_1024.png")) as image:
            self.assertEqual(image.size, (1024, 1024))
            self.assertEqual(image.mode, "RGBA")
            self.assertEqual(image.getpixel((0, 0))[3], 0)
            self.assertGreater(image.getpixel((512, 512))[3], 200)

    def test_ceramic_tile_is_a_1024_square(self):
        with Image.open(os.path.join(ROOT, "art", "cosmos", "ceramic.png")) as image:
            self.assertEqual(image.size, (1024, 1024))
            self.assertEqual(image.mode, "RGB")


if __name__ == "__main__":
    unittest.main()
