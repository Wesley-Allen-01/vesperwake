# Vesperwake

A single-player 3D space combat game for the Mac. You lead a squadron in an experimental fighter bonded to alien technology. The first build contains one handcrafted mission.

## Play

Open `build/Vesperwake.app` and choose **Launch mission** from the title menu.

The mission runs in this order.

1. Launch from the carrier and survey the star system. Fly to each beacon and hold inside its ring until the scan finishes. A turquoise diamond marks the next beacon. At the screen edge it becomes a chevron with the beacon name and range, and a marker also rides the compass strip. If you stray or stall, the Kestrels lead the way, the objective reads "Follow Kestrels" and the beacon marker pulses. Completing the survey opens the gate.
2. Defend against the first wave, then the second. A red warning appears under the reticle when a hostile locks onto you. Break away before the shot lands.
3. Destroy the brood heart. Its plates seal and it telegraphs each attack with a warning. When a plate breaks the core opens for a few seconds. The screen edge, boss bar and target mark turn gold with a "CORE OPEN" cue. Fire at the core then. Three plates guard it. Victory comes when it falls. Defeat comes when your hull reaches zero.
4. Your first kill leaves a signal that drifts to your ship. When it reaches you, the ship evolves and fires twin shots.

Victory and defeat both offer a replay or retry, and the title menu returns you to the start.

### Power and evasion

- **R** cycles power between Balanced, Engines, Shields and Weapons. Engines add thrust and recharge energy faster. Shields reduce incoming damage and recover faster. Weapons fire faster.
- **Shift** evades for a short burst in the direction you are moving. You take no damage while the burst lasts, and it costs energy.
- **Tab** locks the nearest target. The reticle leads the target so your shots intercept it.

## Controls

### Keyboard and mouse

| Action | Input |
| --- | --- |
| Thrust / Reverse | W / S |
| Strafe left / right | A / D |
| Ascend / Descend | Space / C |
| Roll left / right | Q / E |
| Turn left / right | Left / Right arrow |
| Pitch up / down | Up / Down arrow |
| Steer | Mouse |
| Fire | Left mouse button |
| Boost | Right mouse button or B |
| Evade | Shift |
| Inertial drift (toggle) | F |
| Camera (cockpit / chase) | V |
| Power | R |
| Lock target (toggle) | Tab |
| Pause | Esc |

Boost works on B whenever no other action uses B. This helps on a trackpad, where holding both mouse buttons is unreliable.

### Controller

| Action | Input |
| --- | --- |
| Thrust / Reverse | Left stick up / down |
| Strafe | Left stick left / right |
| Ascend / Descend | D-pad up / down |
| Roll | Left / right shoulder |
| Turn and pitch | Right stick |
| Fire | Right trigger |
| Boost | Left trigger |
| Evade | A |
| Inertial drift (toggle) | B |
| Camera | X |
| Power | Y |
| Lock target | Right stick button |
| Pause | Start |

### Menus and options

Navigate menus with the arrow keys or the D-pad. Confirm with Enter or A. Go back with Esc or Start.

Open **Settings** to change these options.

- **Controls** remaps every action. Choose a row, then press the new key, mouse button or pad input. Esc or Start cancels. A new binding that is already in use swaps with the old one. **Defaults** restores the original layout.
- **Aim speed** sets mouse and stick sensitivity from 50% to 200%.
- **Shake**, **Motion blur** and **Flashes** turn those effects on or off.

Settings save to `user://flight.cfg`. Flight pauses automatically when the app loses focus.

## Run from source

Run these commands from the project root.

```sh
scripts/godot                                   # open the Godot editor
scripts/godot --headless --editor --import      # import assets after a fresh checkout or new files
scripts/godot --headless -- --smoke-test        # scripted pilot without a window
scripts/godot --path . -- --smoke-test          # same pilot in a window
scripts/test                                    # every headless suite, then the mission smoke test
```

Arguments after `--` are passed to the game.

## Test

`scripts/test` runs every headless suite (flight, aiming, smoke pilot, menu input, Python tools) and the mission smoke test, and exits nonzero if any fails. `scripts/test --quick` skips the mission smoke test, and `scripts/test --audio` adds the slow native audio fixture. `docs/testing.md` lists each suite's own command, the prerequisites (Godot, `numpy`, `Pillow`) and how to add a test.

## Build the Mac app

```sh
scripts/export-mac.sh
```

The script imports the project, exports a release build for arm64, verifies the code signature and prints the app path. The result is `build/Vesperwake.app`. A failed export restores the previous build.

## Toolchain

The project targets Apple silicon Macs and uses Godot 4.8 with Forward+ and Metal.

1. Install the Godot 4.8 stable macOS editor as `.tools/Godot.app`. The download is at https://godotengine.org/download/archive/4.8-stable/
2. Place the official Godot 4.8 export templates archive, `macos.zip`, in `.tools/export_templates/4.8.stable/`. The same archive page has the templates.
3. Python 3 runs the optional asset tools in `sound/tools/` and `art/brand/`.

`scripts/godot` and `scripts/export-mac.sh` stop with an install message when the editor or templates are missing. `.tools/` and `build/` are not committed.

## Diagnostics

Pass these flags after `--`.

| Flag | Effect |
| --- | --- |
| `--smoke-test` | Plays the full mission with a scripted pilot. `--pilot=expert\|novice\|lazy` picks the pilot. The default `expert` is the regression run. `novice` must end in victory and `lazy` in defeat, and an unknown name exits 1 before the mission starts. It covers the title, settings, launch, the survey, off-course guidance, pause, cockpit view, combat, boss, evolution, victory, replay, defeat, retry and return to the title. It quits with `SMOKE PASS` or `SMOKE FAIL`. Autopause is off. |
| `--benchmark` | Records frame times during quiet flight, dense combat and the boss after a 24-frame warmup, using 180 frames per sample. It prints mean, median, p95, p99 and worst frame time with video memory, draw calls, triangles and the peak bolts and enemies seen. It needs a display. Process memory is not available from the release build, so read it from `ps -o rss`. |
| `--no-vsync` | Turns vsync off so a benchmark shows real GPU headroom. Without it frames sit at the 16.67 ms display limit. |
| `--capture-dir=/absolute/path` | Saves a PNG at each pilot stage after waiting for fading panels to finish. It needs a display. |

Example for the exported app. Add `--no-vsync` for headroom numbers.

```sh
build/Vesperwake.app/Contents/MacOS/Vesperwake -- --smoke-test --benchmark --capture-dir=/private/tmp/vesperwake-captures
```

## Scope of the first mission

Included.

- One star system around the carrier Angelus, with a fixed mission length
- Six-degree-of-freedom flight with assisted handling and optional inertial drift
- Cockpit and chase cameras
- Two combat waves and the boss encounter
- Predictive aiming, evasion and power management
- The evolution after the first kill
- Victory, defeat, retry and replay
- Remappable keyboard, mouse and controller input

Not yet complete.

- Final HUD and interface art polish
- Hand-modelled ship art (all ships are generated procedurally in code)
- Hand-checked mission pacing and balance with a human pilot
- Controller and non-default resolution testing

See `ROADMAP.md` for what has shipped and what comes next. Concept art lives in `docs/concept/first-light.png`. Project guidance for contributors is in `AGENTS.md`.
