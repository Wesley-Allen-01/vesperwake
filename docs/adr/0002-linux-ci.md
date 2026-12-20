# 0002. CI on hosted Linux runners, with main protected by required checks

Date: 2026-12-19. Status: accepted. Issue: #32.

## Context

Several agents now work in parallel and open their own PRs. Until now the only evidence that a PR passed was the test output its author pasted. The repository became public, which makes GitHub-hosted runners free without a minute limit and makes rulesets available.

## Decision

- **`test` workflow** (`.github/workflows/test.yml`) runs `scripts/test` on `ubuntu-24.04` for every PR and every push to `main`. It downloads the official Godot 4.8 Linux build, caches it, points `scripts/godot` at it through `GODOT_BIN`, installs Python 3 with numpy and Pillow, and imports the project before testing. All suites already run with `--headless`, which uses Godot's dummy renderer and audio driver, so Linux behaves like the Mac for these checks.
- **`pr-hygiene` workflow** runs `.github/scripts/pr_hygiene.py`, which parses the body as CommonMark with `markdown-it-py` so code blocks, HTML and comments never count, and validates what it declares: a closing reference outside HTML comments, and one `## Review` section with one named `Reviewer:` and exactly one `Verdict: pass`. The owner's policy that author and reviewer come from different model families is stated in AGENTS.md. The check cannot prove the review happened, so whoever lands the PR confirms it was done on the current head.
- **A ruleset on `main`**, enabled once this lands, requires a PR, requires both checks to pass on a branch that is up to date with `main`, and blocks force-pushes and deletion. It requires no approvals, because the owner is the only human and agents push as the owner's account.
- Merge commits only. Head branches are deleted on merge.

## Why not a self-hosted runner on the Mac

It would match the target hardware, but it only runs while the Mac is awake, competes with local agents for CPU, needs a registered runner process, and does not start from a clean machine. Nothing the headless suites check depends on Metal or Apple Silicon.

## Consequences

- Each merge to `main` makes other open PRs out of date; they rebase and rerun CI before merging. This is deliberate: it catches conflicts that each PR passes alone.
- The macOS audio fixture (`scripts/test --audio`), frame-time and memory measurements, visuals and the exported-app playthrough are still checked by hand on the target Mac.
- A macOS export job was considered and declined for now.
