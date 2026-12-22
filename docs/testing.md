# Testing

Everything here is free, runs headless on the Mac and fails with a nonzero exit code. The choice of runners is recorded in `docs/adr/0001-headless-test-harness.md`.

## CI

Every PR and every push to `main` runs `scripts/test` on GitHub's Linux runners (`.github/workflows/test.yml`), with the official Godot 4.8 Linux build passed in through `GODOT_BIN`. A second check, `pr-hygiene`, validates the PR body: a `Closes #n` outside comments and a `## Review` section naming the reviewer with `Verdict: pass` (see `.github/pull_request_template.md`). It checks the declaration, not the review itself. Once the `main` ruleset from #32 is enabled, `main` accepts only PRs whose two checks pass on a branch that is up to date with `main`. The `--audio` fixture, performance and visuals are not covered by CI; check them on the Mac. See `docs/adr/0002-linux-ci.md`.

Both workflows install from `requirements-ci.txt` with hash checking. To reproduce that environment on the target Mac, use a fresh Python 3.12 virtual environment and run `python -m pip install --require-hashes --only-binary=:all: -r requirements-ci.txt`. When updating a pin, verify the wheel hashes against PyPI for Linux x86_64 and macOS arm64.

## Prerequisites

- Godot 4.8 at `.tools/Godot.app` (see the README toolchain section). `scripts/godot` stops with an install message when it is missing.
- After a fresh checkout or new files, import once: `scripts/godot --headless --editor --import`.
- Python 3 with `numpy`, `Pillow` and `markdown-it-py` for the Python suites: `python3 -m pip install numpy Pillow markdown-it-py`.
- `ffmpeg` is needed only to re-bake sound, not for the tests.

## Run everything

```sh
scripts/test            # every suite below, then the mission smoke test
scripts/test --quick    # skip the mission smoke test
scripts/test --audio    # also run the native audio fixture (slow, see below)
```

It prints one `== name: pass` or `== name: FAIL` line per suite, then `ALL PASS`, or `FAILED: <names>` and exit code 1. The game and Godot suites also fail on a `SCRIPT ERROR` or `Parse Error` in the log. The isolated enemy type check handles its own expected diagnostics as described below.

## Run one suite

| Suite | Command | Covers |
| --- | --- | --- |
| flight | `scripts/godot --headless --script res://tests/flight/flight_test.gd` | The flight module: tuning presets, settling, power cycle, evade, reset. |
| aim | `scripts/godot --headless --script res://tests/aim/aim_test.gd` | Predictive aiming. With a locked, moving target, the HUD lead marker sits ahead of the target's motion. Reversing the lead offset in `intercept()` fails it. It also checks that killing the locked target releases the lock, so the next wave is not auto-locked. |
| enemy-types | `python3 tests/combat/check_enemy_types.py` | Checks enemy fields and methods at parse time in the model, game and smoke pilot. |
| combat | `scripts/godot --headless --script res://tests/combat/combat_test.gd` | Characterizes target ranking, lead, snap cones, fighter roles and evasion, boss attack cycles, plate damage, resealing and collapse. Also tests a fourth plate, invalid curtain widths, charges without tracking time and startup rejection of an empty stage list. |
| controls | `scripts/godot --headless --script res://tests/controls/controls_test.gd` | Binding capture and storage against an isolated config file: keys, mouse buttons, both stick directions and triggers, the 0.8 stick threshold, cancel and ignored input, duplicate swaps, the B boost fallback, Defaults, labels and fallbacks, the save and reload round trip, and loading `tests/controls/fixtures/legacy_flight.cfg`, written by the original controls module. |
| input-routing | `scripts/godot --headless --script res://tests/controls/input_routing_test.gd` | Real input events (keys, mouse, pad buttons, sticks, triggers) into the running game: held and discrete actions with default and remapped bindings, rebinding through the pause menu and controls panel, page wrap, HUD labels, and restart from the saved file. Uses a temporary config; fails if the owner's `flight.cfg` changes. |
| restart | `scripts/godot --headless --script res://tests/restart/restart_test.gd` | Dirty restart: evolve, fight, lock, announce and burn rng, then Restart mission and return to title. The first frame and first shot must match a fresh launch, including ship art, rng, gun side and message. |
| smoke-pilot | `scripts/godot --headless --script res://tests/smoke/pilot_test.gd` | The smoke pilot's own strictness: profiles, stages, styles, one-shot checkpoints (counting the captures started), declared outcomes. |
| ship-art | `scripts/godot --headless --script res://tests/art/ship_art_test.gd` | Ship art contract for all four kinds: build, animate through the factory's public calls, evolution (hull, canopy, wings, fronds, cockpit screens), per-instance shader parameters, boss unfurl, reset after a restart, that animating one instance leaves another untouched, and the strict paths: an unknown kind builds nothing, and a missing, renamed or extra attachment, screen or pivot is a bind error. Expect two `ERROR: models.gd: unknown ship kind` lines in its log; they are the loud failure under test. |
| ship-entry | `scripts/godot --headless --script res://tests/art/ship_entry_test.gd` | The game's real entry points when the ship factory rejects a ship: startup attaches nothing, `launch` stays on the title, and `spawn_wave` returns to the title, with no null dereference, no half-built scene and no leaked node. a wave scheduled during flight that fails leaves the reset state alone. Expect `ERROR: test: forced factory failure` lines in its log. |
| ship-startup | `scripts/godot --headless --script res://tests/art/startup_failure_test.gd` | Launches the real game in a second Godot process with a cockpit that fails to bind and checks the process: exit code 1, no animation of the missing ship, no script error or invalid access, no detached node left, processing stopped. Relaunches the running engine binary, so it works with `GODOT_BIN` on CI. |
| hud | `scripts/godot --headless --script res://tests/hud/hud_test.gd` | HUD message and pulse timers driven through the HUD's event handlers: a repeated message slides in again, toggles pulse even when they cancel out in one frame, snapshots alone play no pulse. |
| hud-speedlines | `scripts/godot --headless --script res://tests/hud/speedline_test.gd` | Boost speedlines follow the Motion blur setting: none with it Off, drawn with it On. |
| mesh | `scripts/godot --headless --script res://tests/mesh/mesh_test.gd` | Indexed mesh topology, winding, normals, color and UV seams, and built ship, carrier and rock surfaces. Also that enemy armor samples the hull cross-section, blade paint follows the blade geometry, and malformed loft, tube, blade and empty-mesh input is refused with the generator named (those refusals print `ERROR:` lines by design). |
| score-catalog | `scripts/godot --headless --script res://tests/score/catalog_test.gd` | Manifest validation (tempo, renamed stems, missing or unknown keys, UNSET stingers, stream types), bank loading, pre-load phase requests, stem activity, the pad transport staying live when faded out, invalid IDs, and shutdown restoring the music bus. |
| menu-input | `scripts/godot --headless -- --menu-input-test` | Menu navigation with synthetic keyboard, pad and stick events through the real input stack. |
| python | `python3 -m unittest discover -s tests/python -v` | `sound/tools` DSP, manifest-driven audio bakes (tempo, filenames, variant counts, stem timing and WAV format), SFX synthesis and music tables (chord records, stinger table, choir rotation), the offline art bakers (icon, carrier tile and sky bake at reduced size, in temporary directories), the `art/cosmos/source/contract.json` agreement between bakers, shaders and loaders, the committed icon and hull tile, and the PR body check (`.github/scripts/pr_hygiene.py`), and that `gameplay/physical_keys.gd` lists exactly the engine's `Key` enum values (needs `GODOT_BIN` or `.tools`). The sky bake needs `clang++` and is skipped without it. |
| mission-smoke | `scripts/godot --headless -- --smoke-test` | The whole mission through the scripted pilot. Expect `SMOKE PASS`. |
| audio (opt-in) | `sh tests/audio/run.sh` | Exports a native macOS fixture app and runs it with the dummy audio driver. Needs `.tools/export_templates/4.8.stable/macos.zip`. Writes `tests/audio/report.json`, then exits 1 if no fresh report was written, the app exited nonzero, or the report lists any failure or a music loop that stopped or failed to wrap. Prints `AUDIO FIXTURE PASS` on success. It exercises live beat cuts, cancellation, ducking, spatial pan and shutdown. It takes about two minutes and changes the committed report; restore it with `git checkout tests/audio/report.json` unless you mean to update it. |

Exit behavior: Godot suites call `quit(1)` on failure and the game flags quit with 1. Python suites exit 1 on failure. Headless runs print `ObjectDB instances were leaked` at exit. That is expected and does not affect the exit code.

### Enemy type checks

Godot 4.8 accepts some unknown members by default and can exit zero after a parse error. The `enemy-types` suite runs `scripts/godot --headless --check-only` in a fresh temporary project. It copies all Git-tracked GDScript sources so preloads can cross directories. Stage new script dependencies with Git before running this check. It treats unsafe property and method access as errors there. It never reads or writes the checkout’s `override.cfg`. In the copy, the smoke pilot’s `game` is typed as the real main script so chained enemy accesses are checked even though the pilot also accepts a fake game in tests.

The suite first requires Godot to diagnose deliberate mistakes on `Foe`, `Boss.Attack` and `Boss.Stage`. It checks all three enemy model files without exemptions. In the two consumers it ignores only unsafe accesses on `Variant`, `InputEvent`, `Resource` and `Node` from dynamic game services. Keep enemy references typed, and add new production consumers to `CONSUMERS`. If Godot’s diagnostic format changes, inspect the probe output before updating the check.

### Smoke pilot options

```sh
scripts/godot --headless -- --smoke-test                    # expert pilot, full mission
scripts/godot --headless -- --smoke-test --pilot=novice     # balance probe, must end in victory
scripts/godot --headless -- --smoke-test --pilot=lazy       # balance probe, must end in defeat
```

An unknown `--pilot=` value prints the accepted names, `SMOKE FAIL`, and exits 1 before the mission starts. The probes stop at the first ending and fail if it is not the outcome declared in `PROBE_OUTCOME` in `gameplay/smoke.gd`. Change that table on purpose when a balance change flips an outcome.

## Add a test

1. Put the file in `tests/<area>/<name>_test.gd`, `extends SceneTree`, with the `check()` helper, a final `quit(1 if failures > 0 else 0)`, and a header comment holding the run command.
2. To drive the game, instantiate `res://main.tscn`, call `set_physics_process(false)`, add it to `root` in `_initialize()`, and start the checks from the first `_process` call. Step with `game.step(1.0 / 60.0)`. See `tests/aim/aim_test.gd`.
3. Assert gameplay through input actions, `hud_data()`, end screens, signals and visible effects. Seed positions and velocities as needed. Avoid assertions on internal enemy state or AI timers.
4. Add the suite to `scripts/test` and to the table above.
5. Prove it can fail: break the behavior it protects, confirm a nonzero exit, and restore the code.

Python tests go in `tests/python/test_*.py` and need no registration. The art generators take `--size` and `--output`, so tests bake small versions into a temporary directory. After editing `art/cosmos/source/contract.json`, run `python3 art/cosmos/source/contract.py` to refresh `art/cosmos/contract.gdshaderinc`; a test fails when it is stale.
