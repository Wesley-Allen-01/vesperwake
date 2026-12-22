"""Keep both GitHub Actions workflows on immutable dependencies."""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class CIDependencyTests(unittest.TestCase):
    def test_workflows_use_commit_pins_and_hash_checked_lock(self):
        for workflow in ("test.yml", "pr-hygiene.yml"):
            with self.subTest(workflow=workflow):
                config = (ROOT / ".github" / "workflows" / workflow).read_text()
                references = re.findall(r"^\s*(?:- )?uses: (.+)$", config, re.MULTILINE)
                self.assertTrue(references)
                for reference in references:
                    self.assertRegex(reference, r"^[^@\s]+@[0-9a-f]{40} +# v\d+\.\d+\.\d+$")
                installs = re.findall(
                    r"^[ 	]*run: '?python -m pip install ([^'\n]+)'?$",
                    config,
                    re.MULTILINE,
                )
                self.assertEqual(
                    installs, ["--require-hashes --only-binary=:all: -r requirements-ci.txt"]
                )
