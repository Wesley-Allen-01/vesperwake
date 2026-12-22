"""The offline bakers, the shaders and the scripts that load their output agree through contract.json."""
import math
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
COSMOS = ROOT / "art" / "cosmos"
sys.path.insert(0, str(COSMOS / "source"))
import contract


class ArtContractTests(unittest.TestCase):
    def test_committed_shader_include_matches_contract(self):
        self.assertEqual(contract.SHADER_INCLUDE.read_text(), contract.shader_include(),
                         "run python3 art/cosmos/source/contract.py")

    def test_shaders_read_the_contract(self):
        for name, needles in {"heavens.gdshader": ["SKY_SUN_DIRECTION"],
                              "plates.gdshader": ["PANEL_PAINT_CHANNEL", "PANEL_HEIGHT_CHANNEL",
                                                  "PANEL_GLOSS_CHANNEL"]}.items():
            source = (COSMOS / name).read_text()
            self.assertIn('#include "res://art/cosmos/contract.gdshaderinc"', source)
            for needle in needles:
                self.assertIn(needle, source)
        self.assertNotRegex((COSMOS / "heavens.gdshader").read_text(), r"vec3\(-?0\.\d+,\s*-?0\.\d+,\s*-?1\.0\)")

    def test_loaders_use_the_contracted_file_names(self):
        self.assertIn(f'res://art/cosmos/{contract.SKY["output"]}', (ROOT / "art" / "world.gd").read_text())
        self.assertIn(f'res://art/cosmos/{contract.PANELS["output"]}', (COSMOS / "carrier.gd").read_text())
        for name in (contract.SKY["output"], contract.PANELS["output"]):
            self.assertTrue((COSMOS / name).is_file(), name)

    def test_export_icon_is_the_icon_the_builder_makes(self):
        brand = ROOT / "art" / "brand"
        source = (brand / "build_icon.py").read_text()
        icns = re.search(r'ICNS_NAME = "([^"]+)"', source).group(1)
        self.assertIn(f'application/icon="res://art/brand/{icns}"', (ROOT / "export_presets.cfg").read_text())
        self.assertTrue((brand / icns).is_file())

    @unittest.skipUnless(shutil.which("clang++"), "optional sky compiler")
    def test_sky_glare_sits_where_the_shader_looks_for_the_sun(self):
        x, y, z = contract.SKY["sun_direction"]
        length = math.sqrt(x * x + y * y + z * z)
        u = math.atan2(x, -z) / (2 * math.pi) + 0.5
        v = -math.asin(y / length) / math.pi + 0.5
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / "source"
            source.mkdir()
            for item in (COSMOS / "source").iterdir():
                if item.suffix in {".py", ".cpp", ".json"}:
                    shutil.copy(item, source)
            out = Path(tmp) / "sky.png"
            subprocess.run([sys.executable, source / "bake.py", "--size", "512", "--output", out],
                           check=True, capture_output=True)
            with Image.open(out) as image:
                pixels = np.asarray(image, dtype=float)
        warm = pixels[:, :, 0] - pixels[:, :, 2]
        row, column = np.unravel_index(np.argmax(warm), warm.shape)
        self.assertAlmostEqual(column / 512, u, delta=0.01)
        self.assertAlmostEqual(row / 256, v, delta=0.02)


if __name__ == "__main__":
    unittest.main()
