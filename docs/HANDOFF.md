# Vesperwake handoff

Date recorded 2026-12-14. Updated by the integration and release QA pass.

## Status

The first mission is built, exported and passes the scripted pilot in the exported native app on the target Mac. `build/Vesperwake.app` is current with the source (no source file is newer than the binary). The owner has since played it by hand (see Hands-on findings). Planned work is in `ROADMAP.md`.

- App: `/Users/wesleyallen/Developer/space_invaders_3d/build/Vesperwake.app` (arm64, ad-hoc signed, `codesign --verify --deep --strict` passes, bundle id `com.wesleyallen.vesperwake`).
- Release screenshots, unedited captures from the exported app in a Metal window: `build/screenshots/01-title.png` (title fully faded in), `02-chase.png`, `03-cockpit.png`, `04-boss.png` (boss at 124 m, chase), `05-boss-core-open.png` (gold core-open cue).

## Verified on the exported app

Run on an Apple M2 (10-core GPU), Metal 4.0, Forward+, window 1440x900 px, 3D scale 1.0, vsync on, shake, blur and flashes on.

- `scripts/export-mac.sh` finished and signed the app. The only export warning is that `tests/audio/fixture` holds a second `project.godot` and is ignored.
- Command: `build/Vesperwake.app/Contents/MacOS/Vesperwake -- --smoke-test --benchmark --capture-dir=/private/tmp/vesperwake-captures-b` in a real window. Result `SMOKE PASS`, exit code 0, 15 captures. The log has no warning, error, shader message, `No component at` line or leak message. The app quits on its own.
- Covered by the pilot: title, settings, bindings panel, launch, flight response, drift, power, evade, pause, chase and cockpit cameras, survey beacons, off-course guidance, gate, three waves, target lock, evolution, armor deflection, three exposed plates, boss death, victory, replay reset, defeat, retry, return to title. Mission length 153 s for the expert pilot (survey 39 s, swarm 23 s, boss 91 s).
- Captures checked by eye: title, settings, controls, launch, chase, cockpit, beacon, gate, combat and evolution, boss (far and close), core open, boss cockpit, victory, defeat. Ships, cockpit, planet, carrier and HUD all render and read well.
- Launched separately with no flags through `open -n build/Vesperwake.app`: the process stayed up, the window was on screen (720x482 pt, 1440x900 px), CPU ~37%, RSS ~670 MiB at the title. A `SIGTERM` closed it. I could not take a screenshot or send input to that run (macOS denies screen capture and automation to this tool), so the visible, usable title for a flag-free launch rests on the identical title capture from the diagnostic run plus the window check.

### Frame times and memory

1440x900 px window, vsync on (display limit 16.67 ms), 180 frames per sample, from the final run:

| Sample | mean | p95 | p99 | worst | draws | triangles |
| --- | --- | --- | --- | --- | --- | --- |
| Quiet flight | 16.67 ms | 17.21 | 17.61 | 17.70 | 158 | 262k |
| Dense combat (3 enemies, up to 12 bolts) | 16.67 ms | 17.23 | 17.61 | 17.63 | 160 | 301k |
| Boss | 16.66 ms | 17.09 | 17.26 | 17.40 | 362 | 293k |

Held at 60 fps with no drops. With `--no-vsync` the same samples run at 3.05 ms (quiet), 2.90 ms (dense) and 3.10 ms (boss) mean, p99 at most 3.43 ms, so roughly 5x headroom at this size. Video memory 453 MiB. Process RSS peaked near 690 MiB across the whole run (`ps -o rss`, sampled every 2 s). No higher resolution, no 3D scale change and no sustained-play thermal test was done.

### Bugs fixed in this pass

- Solid orange block over the screen for several seconds after the first kill. The gate beacon's core sphere swelled to 10 m radius around the player and stayed visible through combat. The core is now hidden once the survey finishes and the whole beacon hides when combat starts (`main.gd`, `navigate`, `pulse_beacon`).
- Smoke captures fired before fading panels finished, so the title was missing or half drawn. `gameplay/smoke.gd` now waits real seconds per capture (`SETTLE`), and also takes a `boss-close` capture.
- Announcements sat on top of the chase-camera ship. They now sit lower and narrower (`ui/hud.gd`, `_draw_message`).
- Vitals bars were hard to read over the cockpit dash. They now have a backing plate.
- Exit leaks (`ObjectDB instances were leaked`, `resources still in use`) from audio playbacks held at quit. `main.gd` now handles quit through `quit_game()` (stop audio, free players, wait four frames) and the smoke test uses it. The exported app now exits clean.
- Benchmark: `static_MiB` always printed 0 in a release build, so it was removed. The dense sample now waits for real combat and reports peak bolts and enemies. `--no-vsync` was added.

## Hands-on findings

The owner played the build with an Xbox controller. They liked the movement. Some menu controls felt off, but the exact symptom is unknown and nothing has been changed for it. The Xbox menu review in `ROADMAP.md` must reproduce it first. The mission is still not verified end to end by hand for defeat, retry, victory and replay.

### Xbox menu report (2026-12-15, issue #1)

The owner tested the existing main-branch menu with an Xbox controller on 2026-12-15 and reported, as stated by them:

- The menus showed keyboard and mouse prompts.
- One intended up or down push sometimes moved the selection 1 to 3 rows.
- They could not select with the controller and used a trackpad click to launch.
- Follow-up: they mainly used the left analog stick (D-pad behavior is unconfirmed). macOS IOHIDDevice listed an Xbox Wireless Controller over Bluetooth.

Not confirmed: exact controller model and revision, which button they pressed to select, build identifier, bindings in use, and behavior of B and the other screens. Nothing in that report was physically validated beyond what the owner said. The fix below was first covered by synthetic input tests; the follow-up session is recorded after it.

### Xbox menu fix (branch t3/xbox-menu-navigation, issue #1)

- `gameplay/menu_nav.gd` handles all menu input: A accept, B back, Start/Esc pause and back, D-pad and arrows one row per press, left stick vertical with engage 0.6 / release 0.3 hysteresis, a 0.42 s initial delay and a 0.14 s repeat on the frame clock (independent of axis event rate), and a held stick must return to neutral after a screen change.
- Rebind capture keeps priority, so A and B are bindable; Start cancels; a stick held when capture begins is ignored until neutral.
- Prompts follow the last meaningful device: a connected pad at startup, connect events, any pad button, or a stick past 0.5 switch to large pad prompts (A accept, B back, Start pause) on title, pause, settings, controls, results and the flight controls card; a key, click or 6 px of real mouse travel switches back. Mouse hover cannot move the selection while the pad is active. Disconnect falls back to keyboard prompts with a notice and pauses flight; reconnect restores pad prompts.
- Buttons held across a menu/flight switch are released so a confirming press cannot act in flight.
- Flight bindings and handling are unchanged.
- Test: `scripts/godot --headless -- --menu-input-test` (67 synthetic checks, never writes settings; `controls.persist` is off for that flag and for smoke/benchmark). Baseline on main f3ee7d1 with the same synthetic events: A, B and Start did nothing in the menu, and stick jitter across 0.5 moved three rows (wrapped on a 3-row title). One clean push gave one row, so the 1 to 3 row skip is reproduced only for threshold jitter, not hardware.
- Owner follow-up (2026-12-15): in a second hands-on session the owner reported that the Xbox test build worked. That is their summary only. The exact controller model, button-by-button results, screen-by-screen results, reconnect and the D-pad were not itemised, so no full hardware matrix is claimed.
- Not individually confirmed on hardware: Bluetooth reconnect and disconnect behavior (including auto-pause in flight), the D-pad, B and Start on every screen, rebinding A and B, and real stick noise.

## Remaining limitations

- No full human playthrough, only an informal controller session, no resolutions other than 1440x900, no Retina-native 2880x1800 render test. Quality settings were not tuned because headroom is large at the default size.
- The boss reads fairly small from the chase camera because it faces the player head-on at 110 m or more. A scale or distance pass would make it feel larger.
- Cockpit view: the dash covers the lower HUD hints, which stay readable but dim.
- Headless runs (`scripts/godot --headless -- --smoke-test`) still print `ObjectDB instances were leaked` and `resources still in use` at exit with the dummy audio driver. The windowed and exported app do not.
- The app is ad-hoc signed and not notarised. A copy downloaded from elsewhere needs right-click, Open. A local build opens with a double click.
- The flag-free launch could not be screenshotted from this tool (see above).
- Flashes toggle was checked in settings only, and shake and blur were not compared on and off.

## Repository state

All planned files are present, including `art/models.gd` and `art/ships/`. `tools/agent-watch/` and `Agent Watch.app` are unrelated and are kept out of Git. `.tools/` holds the Godot 4.8 editor and export templates and is not part of the game.

## Commands

```sh
scripts/godot --headless --editor --import                 # import after new files
scripts/godot --headless -- --smoke-test                   # expect SMOKE PASS (leak lines at exit are expected headless)
scripts/test                                               # every headless suite plus the smoke test; see docs/testing.md
scripts/export-mac.sh                                      # build/Vesperwake.app
codesign --verify --deep --strict build/Vesperwake.app
build/Vesperwake.app/Contents/MacOS/Vesperwake -- --smoke-test --benchmark --capture-dir=/private/tmp/vesperwake-captures
build/Vesperwake.app/Contents/MacOS/Vesperwake -- --smoke-test --benchmark --no-vsync --capture-dir=/private/tmp/vesperwake-captures
open -n build/Vesperwake.app                               # normal launch
```

## Next owner

1. Play the exported app by hand: defeat, retry, victory, replay, both cameras, with mouse and with a controller. Judge control feel and pacing.
2. Decide whether the boss needs to read larger and whether to nudge the cockpit HUD.
3. Test at the full Retina resolution and over a long session for thermals, then pick quality settings.
4. Run the Xbox menu review from `ROADMAP.md` before starting v0.2.
5. Do not call the milestone complete until step 1 is done.
