# Vesperwake roadmap

This plan separates what v0.1 shipped from what comes next. Each phase has a checklist and acceptance criteria. Work stays inside the zero-cost budget and keeps the targets in `AGENTS.md`. Phases are ordered by priority, but v0.2 and the Xbox menu review come first because they fix how the game feels to play.

## Shipped in v0.1

The first mission is a playable baseline tagged `v0.1`. See `docs/HANDOFF.md` for verification details.

- [x] One star system around the carrier Angelus with launch, survey beacons and a gate
- [x] Six-degree-of-freedom flight with assisted handling, optional inertial drift, boost and evade
- [x] Cockpit and chase cameras
- [x] Two combat waves, then a boss with armor plates and an exposed core
- [x] Predictive aiming, target lock, power management, and the evolution after the first kill
- [x] Victory, defeat, retry, replay and return to title
- [x] Remappable keyboard, mouse and controller input with saved settings
- [x] Procedural ships, generated sound bank and score, brand icon and concept art
- [x] Scripted smoke test, benchmark mode, audio fixture test and a signed arm64 export script

Known gaps carried forward. No human playthrough of the full mission, no controller test at the time of v0.1, no Retina-native render test, no sustained thermal test.

## Findings from the first hands-on play

- The player liked the movement and wants it kept as a reference. v0.1 stays available for comparison.
- The Xbox controller felt off in some menus. The exact symptom is unknown and nothing has been fixed yet. The review below must reproduce it first.

## v0.2 Flight and Fury

Keep v0.1 intact for side by side comparison. Develop v0.2 behind a clear switch or on a branch so the old handling can be tested at any time.

### Handling

- [ ] Tag `v0.1` and keep a way to run the old handling for comparison
- [ ] Reduce float and make braking fast and predictable
- [ ] Remove forced cruise by default and keep it as an option
- [ ] Tighten direction changes with automatic bank and stabilization
- [ ] Keep inertial drift as an optional mode
- [ ] Make boost a controlled burst with a clear cost, cooldown and feedback

Acceptance. A pilot can stop from full speed in a short, repeatable distance. Releasing all input never leaves the ship drifting unless drift mode is on. Turns feel direct with no overshoot. Boost never makes the ship uncontrollable. A side by side run with v0.1 shows the difference to the owner.

### Aiming and focus

- [ ] Cursor-directed aiming that is independent of ship heading within a limited arc
- [ ] Predictable aim assist and lead indicator
- [ ] Right-click focus (precision aim) with boost moved or rebound so they no longer conflict
- [ ] Gamepad equivalent for aim and focus
- [ ] Tutorial prompts and balance pass for the new model

Acceptance. The reticle moves freely inside its arc and the ship follows at the edge. Assist strength is visible in settings and never pulls the reticle off a target the player is not near. Focus and boost both work on mouse and on a controller without overlapping bindings. A first-time player completes the tutorial without reading the README.

### Damage feedback

- [ ] Hit marker at the reticle
- [ ] Health drain on the target bar
- [ ] Screen and ship flashes with the existing flash setting respected
- [ ] Distinct sound and visual for damage, deflection, kill and exposed core
- [ ] Optional damage numbers

Acceptance. A player can tell in one glance and by sound whether a shot damaged, glanced off armor, killed or hit an exposed core. Damage numbers can be switched off. Effects respect the shake and flash settings.

### Xbox menu review

Do this first and record the result in `docs/HANDOFF.md`.

- [ ] Reproduce the felt issue with a physical Xbox controller in the title, pause, settings, rebind and results screens
- [ ] Check D-pad and stick repeat rate and deadzone
- [ ] Check A, B, Back and Start in every screen
- [ ] Check focus highlight and what happens when the focus is lost
- [ ] Check switching between keyboard, mouse and controller mid-menu
- [ ] Confirm no action fires twice and no input leaks from a menu into flight or back
- [ ] Check disconnect and reconnect during menus and during flight

Acceptance. The exact symptom is written down with steps to reproduce. Each screen responds once per press. Stick and D-pad repeat feel steady. Reconnecting a controller restores control without restarting the game. A second hands-on session confirms the menus feel right.

## Phase 2 Visual fidelity

- [ ] Hand-authored or improved materials and surface detail for ships
- [ ] Carrier interior and exterior detail
- [ ] Asteroids and rocks with varied shapes and scale
- [ ] Planets with atmosphere and rings
- [ ] Volumetric light and nebula effects
- [ ] Lighting pass for each region palette
- [ ] Debris and visible damage on ships
- [ ] Anti-aliasing and Retina-native optimization with measured frame times
- [ ] Larger boss scale and distance pass
- [ ] Cockpit and HUD polish, including legibility under bright effects
- [ ] Photo mode

Acceptance. Unedited captures from both cameras show clear silhouettes and readable HUD during the busiest effects. Frame times at the Retina-native size are recorded with settings and stay at 60 fps in dense combat on the M2 MacBook Pro. The boss reads as huge from the chase camera.

## Phase 3 Combat depth

- [ ] Ship abilities
- [ ] Secondary weapons and defensive options
- [ ] Ultimates
- [ ] Enemy AI with more evasive and group behavior
- [ ] Squadron wingmen with orders
- [ ] Destructible capital ships
- [ ] Environmental hazards
- [ ] Boss mechanics beyond plates and core

Acceptance. Encounters differ by enemy mix and tactics. Wingmen help without stealing kills. A capital ship can be taken apart in stages. Combat stays readable in the densest fight.

## Phase 4 Customization and progression

- [ ] Hangar scene
- [ ] Five to eight ships with distinct handling and silhouettes
- [ ] Modules and cosmetics
- [ ] Permanent upgrades and temporary randomized upgrades
- [ ] Visible ship evolution and repairs
- [ ] Save system with salvage

Acceptance. Upgrades visibly change the ship and its handling. Saves survive quitting and a crash. Each ship plays differently in a short test flight.

## Phase 5 Regions

Each region has its own palette, landmarks and enemy flavor.

- [ ] Angelus Reach
- [ ] Shattered Crown
- [ ] Solstice
- [ ] Verdant Abyss
- [ ] Silent Grave
- [ ] Eventide
- [ ] Heart

Acceptance. A screenshot of any region is recognizable at a glance. Regions load and unload without a long stall.

## Phase 6 Campaign and modes

- [ ] Campaign map and branching missions
- [ ] A living invasion that adapts and transforms familiar places
- [ ] Storytelling through scenes, radio and environment
- [ ] Endless survival
- [ ] Expeditions
- [ ] Boss rush
- [ ] Free exploration
- [ ] Challenges and achievements

Acceptance. A full campaign path can be played from start to finish. Each mode can be started from the menu and ends in a clear result with a way to retry.

## Phase 7 Polish and stability

- [ ] Transitions between menu, mission and results
- [ ] Audio mix, dynamic music and spatial audio pass
- [ ] Accessibility options for camera, flashes, text size and control remapping
- [ ] Settings and save cleanup
- [ ] Performance tuning with recorded results
- [ ] Sustained play and thermal testing
- [ ] Stability testing of the exported app, including defeat, retry, victory and replay

Acceptance. A multi-hour session on the M2 MacBook Pro shows no crash and no sustained frame drop. Every setting survives a restart.
