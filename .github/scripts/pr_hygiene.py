"""Checks a PR body for a closing reference and a recorded passing review.

Used by .github/workflows/pr-hygiene.yml with the body in the BODY environment variable, and by
tests/python/test_pr_hygiene.py. It validates what the body declares; whoever lands the PR still
confirms the review happened on the current head.

The body is parsed as CommonMark, so code blocks (fenced or indented), HTML blocks, comments and
inline code never count, quoted text (blockquotes) is ignored, and headings and section boundaries
follow Markdown rather than regexes.
"""

import os
import re
import sys

from markdown_it import MarkdownIt

CLOSING = re.compile(r"(?i)\b(close[sd]?|fix(e[sd])?|resolve[sd]?)\s+#\d+\b")
FIELD = re.compile(r"(?i)^\s*(reviewer|verdict)\s*:\s*(.*?)\s*$")
PLACEHOLDERS = {"", "pending", "tbd", "todo", "none", "n/a", "<model>"}


def _text(inline):
    """Visible text of an inline token, without inline code or HTML. Line breaks are kept."""
    parts = []
    for child in inline.children or []:
        if child.type == "text":
            parts.append(child.content)
        elif child.type in ("softbreak", "hardbreak"):
            parts.append("\n")
    return "".join(parts)


def blocks(body):
    """Yields (kind, section, lines) for each heading and text block outside blockquotes. kind is
    "heading" or "text". section is (tag, lowercase text) of the nearest level 1 or 2 heading at or
    above the block, or None before the first one."""
    tokens = MarkdownIt("commonmark").parse(body or "")
    section, quoted = None, 0
    for i, token in enumerate(tokens):
        if token.type == "blockquote_open":
            quoted += 1
        elif token.type == "blockquote_close":
            quoted -= 1
        if token.type != "inline" or quoted:
            continue
        opener = tokens[i - 1]
        text = _text(token)
        if opener.type == "heading_open":
            if opener.tag in ("h1", "h2"):
                section = (opener.tag, text.strip().lower())
                yield "heading", section, [text]
            continue
        yield "text", section, text.split("\n")


def check(body):
    """Returns the list of problems with the PR body; empty when it passes."""
    errors = []
    text_blocks = list(blocks(body))

    if not any(CLOSING.search(line) for kind, _, lines in text_blocks if kind == "text" for line in lines):
        errors.append("PR body needs a closing reference such as 'Closes #<issue>'.")

    review_headings = [b for b in text_blocks if b[0] == "heading" and b[1] == ("h2", "review")]
    if len(review_headings) != 1:
        errors.append("PR body needs exactly one '## Review' section.")
        return errors

    fields = {"reviewer": [], "verdict": []}
    for kind, section, lines in text_blocks:
        if kind != "text" or section != ("h2", "review"):
            continue
        for line in lines:
            match = FIELD.match(line)
            if match:
                fields[match.group(1).lower()].append(match.group(2).strip().lower())

    reviewers = fields["reviewer"]
    if len(reviewers) != 1 or reviewers[0] in PLACEHOLDERS or reviewers[0].startswith("<"):
        errors.append("The Review section needs one 'Reviewer: <model>' line naming the reviewing model.")
    if fields["verdict"] != ["pass"]:
        errors.append("The Review section needs exactly one 'Verdict: pass' line.")
    return errors


def main():
    errors = check(os.environ.get("BODY", ""))
    for error in errors:
        print(f"::error::{error}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
