"""Exercise reduced-size art bakes with all generated files in a temporary directory."""
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

ART = Path(__file__).resolve().parents[2] / "art"


class OfflineArtTests(unittest.TestCase):
    def bake(self, source, name, size):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        path = root / name
        generator = root / source
        generator.parent.mkdir(parents=True)
        for item in (ART / source).parent.iterdir():
            if item.suffix in {".py", ".cpp", ".json", ".gdshaderinc"}:
                shutil.copy(item, generator.parent)
        subprocess.run([sys.executable, generator, "--size", str(size), "--output", path],
                       check=True, capture_output=True)
        with Image.open(path) as image:
            return image.copy()

    def test_icon_layout_scales_as_a_unit(self):
        for size in (128, 256):
            image = self.bake("brand/build_icon.py", "icon.png", size)
            self.assertEqual((image.size, image.mode), ((size, size), "RGBA"))
            self.assertEqual(image.getpixel((0, 0))[3], 0)
            bounds = image.getchannel("A").point(lambda a: 255 if a > 128 else 0).getbbox()
            np.testing.assert_allclose(np.array(bounds) / size, [0.098, 0.098, 0.902, 0.902],
                                       atol=0.008)

    def test_carrier_channels_cover_resized_tile(self):
        image = self.bake("cosmos/source/panelling.py", "panels.png", 300)
        self.assertEqual((image.size, image.mode), ((300, 300), "RGB"))
        pixels = np.asarray(image)
        for column in range(4):
            paint, height, gloss = pixels[10:27, column * 75 + 12:column * 75 + 22].mean(axis=(0, 1))
            self.assertGreater(paint, 110)
            self.assertGreater(height, 135)
            self.assertGreater(gloss, 65)
        # Both horizontal edges share the recessed seam rather than a missing column.
        self.assertLess(pixels[:, [0, -1], 1].mean(), 40)

    @unittest.skipUnless(shutil.which("clang++"), "optional sky compiler")
    def test_sky_orientation_and_repeat_seam(self):
        image = self.bake("cosmos/source/bake.py", "sky.jpg", 256)
        self.assertEqual((image.size, image.mode), ((256, 128), "RGB"))
        pixels = np.asarray(image, dtype=float)
        self.assertLess(np.mean(np.abs(pixels[:, 0] - pixels[:, -1])), 14)
        # Glare is warm and is above and left of the forward ray at the image center.
        self.assertGreater(pixels[60, 119, 0], pixels[60, 119, 2] + 35)
