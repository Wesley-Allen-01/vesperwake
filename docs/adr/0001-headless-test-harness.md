# 0001. Headless test harness: small custom runners, no GUT

Date: 2026-12-15. Status: accepted. Issue: #12.

## Context

The project had one aggregate check, the mission smoke test, plus two one-off runners: `--menu-input-test` (`gameplay/menu_input_test.gd`) and `tests/flight/flight_test.gd`. Refactors of core rules had nothing narrower to lean on, nothing documented how to run the narrow checks, and the smoke pilot accepted typos in stage, style and profile names and still printed `SMOKE PASS`.

We needed a harness that costs nothing, runs headless on the target Mac, and returns a nonzero exit code on failure.

## Decision

Extend the existing pattern instead of adopting GUT.

- **Godot suites** are `extends SceneTree` scripts under `tests/<area>/`, run with `scripts/godot --headless --script res://tests/<area>/<name>_test.gd`. They print `ok` or `FAIL` per check and call `quit(1)` when any check failed. A suite that needs the running game instantiates `res://main.tscn`, turns off its physics processing and steps `game.step(1.0 / 60.0)` itself, so runs are deterministic and instant. It starts its checks on the first frame because the game finishes building its scene in `_ready`. Suites that need real input events through the full input stack keep using a `--<name>-test` game flag, as `--menu-input-test` does.
- **Python suites** are standard `unittest` files in `tests/python/`, run with `python3 -m unittest discover -s tests/python -v`.
- **The mission smoke test** stays as the end-to-end check. It is strict: stages, pilot styles and profiles are enums, an unknown `--pilot=` value exits 1 before the mission starts, and each non-expert profile declares the outcome it must reach.
- **`scripts/test`** runs everything and exits nonzero if any suite failed. It also treats a `SCRIPT ERROR` or `Parse Error` in the Godot log as a failure, because a script that cannot load can leave Godot exiting 0.
- **The native audio fixture** (`tests/audio/run.sh`) stays opt-in (`scripts/test --audio`). It exports and launches a macOS app.

Suites assert through public observations (HUD data, input, end screens, signals) and not through private fields, so storage refactors do not break them.

## Why not GUT

GUT is free, but it is a third-party addon: it would have to be vendored or fetched, pinned to a Godot 4.8-compatible version and kept current, and it adds a large directory to a repository that currently has none. The needed pieces are small: a `check` helper, an exit code and a runner script. Two existing suites already follow this pattern. Revisit GUT if the suites grow past what a flat `check()` helper handles well (parameterised cases, doubles and spies, per-test setup and teardown).

## Consequences

- Each refactor issue adds its characterization tests under `tests/` and a line in `scripts/test` and `docs/testing.md`.
- Every suite copies about ten lines of `check()` and quit boilerplate. That is accepted until a shared helper earns its place.
- The smoke test remains the only check that plays the whole mission, and it needs no display. Rendering, captures and benchmarks still need a window.
