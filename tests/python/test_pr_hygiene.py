"""Cases for the PR body check in .github/scripts/pr_hygiene.py.

Needs markdown-it-py. Without it the suite is skipped locally and fails in CI (where CI is set).
"""

import os
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / ".github" / "scripts"))
try:
    import pr_hygiene
except ImportError:
    if os.environ.get("CI"):
        raise
    pr_hygiene = None

FENCE = "```"
OK = "Closes #32\n\n## Summary\nx\n\n## Review\nReviewer: GPT-6.2 Sol\nVerdict: pass\nFindings: none\n"
TEMPLATE = (Path(__file__).resolve().parents[2] / ".github" / "pull_request_template.md").read_text()

PASSING = {
    "filled body": OK,
    "bold pass": OK.replace("Verdict: pass", "Verdict: **pass**"),
    "capitalised Pass": OK.replace("Verdict: pass", "Verdict: Pass"),
    "bulleted fields": OK.replace("Reviewer:", "- Reviewer:").replace("Verdict:", "- Verdict:"),
    "bold field names": OK.replace("Reviewer:", "**Reviewer:**").replace("Verdict:", "**Verdict:**"),
    "indented heading": OK.replace("## Review", "  ## Review"),
    "closing hashes": OK.replace("## Review", "## Review ##"),
    "setext heading": OK.replace("## Review\n", "Review\n------\n"),
    "CRLF": OK.replace("\n", "\r\n"),
    "lowercase fixes": OK.replace("Closes", "fixes"),
    "level 3 heading inside review": OK.replace("Findings: none", "### Details\nmore"),
    "fenced example review elsewhere": OK + "\n" + FENCE + "md\n## Review\nVerdict: needs changes\n" + FENCE + "\n",
    "fenced verdict inside the section": OK.replace("Findings: none", "Findings:\n\n~~~~\nVerdict: needs changes\n~~~~"),
    "indented example verdict": OK.replace("Findings: none", "Findings:\n\n    Verdict: needs changes"),
    "HTML example with an open comment": OK + "\n" + FENCE + "html\n<!-- unclosed\n" + FENCE + "\n",
    "quoted example verdict inside the section": OK.replace("Findings: none", "Findings:\n\n> Verdict: needs changes"),
    "thematic break after bullets": OK.replace("Reviewer:", "- Reviewer:").replace("Verdict: pass\n", "- Verdict: pass\n\n---\n"),
    "template comments left in": TEMPLATE.replace("Closes #", "Closes #32")
        .replace("Reviewer: <model>", "Reviewer: Claude Sonnet 5.5")
        .replace("Verdict: <pass | needs changes>", "Verdict: pass"),
}

FAILING = {
    "no closing reference": OK.replace("Closes #32", ""),
    "Closes #12abc": OK.replace("#32", "#32abc"),
    "closing reference only in a comment": OK.replace("Closes #32", "<!-- Closes #32 -->"),
    "closing reference only in inline code": OK.replace("Closes #32", "`Closes #32`"),
    "closing reference only in a fence": OK.replace("Closes #32", FENCE + "\nCloses #32\n" + FENCE),
    "closing reference only in an indented block": OK.replace("Closes #32", "Intro\n\n    Closes #32"),
    "closing reference only in a nested fence": OK.replace("Closes #32", "- item\n\n  " + FENCE + "\n  Closes #32\n  " + FENCE),
    "Review notes heading": OK.replace("## Review", "## Review notes"),
    "## Review###": OK.replace("## Review", "## Review###"),
    "level 1 Review": OK.replace("## Review", "# Review"),
    "two Review sections": OK + "\n## Review\nReviewer: X\nVerdict: pass\n",
    "pass?": OK.replace("Verdict: pass", "Verdict: pass?"),
    "two verdicts": OK.replace("Verdict: pass", "Verdict: needs changes\nVerdict: pass"),
    "needs changes": OK.replace("Verdict: pass", "Verdict: needs changes"),
    "pending reviewer": OK.replace("GPT-6.2 Sol", "pending"),
    "placeholder reviewer": OK.replace("GPT-6.2 Sol", "<model>"),
    "verdict after the next heading": OK.replace("Verdict: pass\nFindings: none\n", "Findings: none\n\n## Other\nVerdict: pass\n"),
    "verdict after a setext heading": OK.replace("Verdict: pass\nFindings: none\n", "Findings: none\n\nOther\n=====\nVerdict: pass\n"),
    "whole review in a fence": "Closes #32\n" + FENCE + "\n## Review\nReviewer: X\nVerdict: pass\n" + FENCE + "\n",
    "fields in a tilde fence": "Closes #32\n\n## Review\n~~~\nReviewer: X\nVerdict: pass\n~~~\n",
    "fields in an indented block": "Closes #32\n\n## Review\n\n    Reviewer: X\n    Verdict: pass\n",
    "fields in an HTML block": "Closes #32\n\n## Review\n\n<div>\nReviewer: X\nVerdict: pass\n</div>\n",
    "unclosed fence swallows the rest": "Closes #32\n" + FENCE + "\n## Review\nReviewer: X\nVerdict: pass\n",
    "Review section only in a blockquote": OK.replace("## Review\n", "> ## Review\n>\n"),
    "fields only in a blockquote": OK.replace("Reviewer: GPT-6.2 Sol\nVerdict: pass", "> Reviewer: GPT-6.2 Sol\n> Verdict: pass"),
    "unfilled template": TEMPLATE,
    "empty body": "",
}


@unittest.skipIf(pr_hygiene is None, "markdown-it-py is not installed (pip install markdown-it-py)")
class PrHygieneTest(unittest.TestCase):
    def test_passing_bodies(self):
        for name, body in PASSING.items():
            with self.subTest(name):
                self.assertEqual(pr_hygiene.check(body), [])

    def test_failing_bodies(self):
        for name, body in FAILING.items():
            with self.subTest(name):
                self.assertNotEqual(pr_hygiene.check(body), [])


if __name__ == "__main__":
    unittest.main()
