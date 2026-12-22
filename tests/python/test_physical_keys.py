"""gameplay/physical_keys.gd must list exactly the engine's Key enum, less NONE, SPECIAL and UNKNOWN.

The engine is asked for its API dump (`--dump-extension-api`, run in a temporary directory), so an engine
upgrade that adds or renames a key fails here until the list is regenerated. Uses GODOT_BIN, else .tools/Godot.app.
Without a Godot binary the test is skipped locally and fails in CI (where CI is set).
"""

import json
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EXCLUDED = {"KEY_NONE", "KEY_SPECIAL", "KEY_UNKNOWN"}


def godot_binary():
    path = os.environ.get("GODOT_BIN") or str(ROOT / ".tools" / "Godot.app" / "Contents" / "MacOS" / "Godot")
    return path if os.access(path, os.X_OK) else None


class PhysicalKeysTest(unittest.TestCase):
    def test_list_matches_the_engine_key_enum(self):
        binary = godot_binary()
        if binary is None:
            if os.environ.get("CI"):
                self.fail("no Godot binary: set GODOT_BIN")
            self.skipTest("no Godot binary")
        with tempfile.TemporaryDirectory() as work:
            subprocess.run([binary, "--headless", "--dump-extension-api"], cwd=work, check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
            api = json.loads((Path(work) / "extension_api.json").read_text())
        key = next(e for e in api["global_enums"] if e["name"] == "Key")
        engine = sorted(v["value"] for v in key["values"] if v["name"] not in EXCLUDED)
        source = (ROOT / "gameplay" / "physical_keys.gd").read_text()
        body = source.split("const CODES := [", 1)[1].split("]", 1)[0]
        listed = sorted(int(n) for n in re.findall(r"\d+", body))
        self.assertGreater(len(engine), 100)
        self.assertEqual(listed, engine)


if __name__ == "__main__":
    unittest.main()
