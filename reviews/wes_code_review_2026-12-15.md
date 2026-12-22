# Wes code review: vesperwake (space_invaders_3d)

- Date: 2026-12-15
- Commit: f3ee7d1 on main, with uncommitted changes in: .gitignore, AGENTS.md, docs/agents/ (untracked). All three are documentation or config, not code.
- Scope: main.gd, main.tscn, project.godot, export_presets.cfg, gameplay/*.gd, ui/hud.gd, sound/score.gd, sound/tools/*.py, art/models.gd, art/world.gd, art/ships/*.gd, art/cosmos/carrier.gd, art/cosmos/*.gdshader, art/cosmos/source/{bake.py,panelling.py,vault.cpp}, art/brand/build_icon.py, scripts/godot, scripts/export-mac.sh, tests/audio/run.sh, tests/audio/fixture/{main.gd,main.tscn,project.godot,export_presets.cfg}, tests/audio/report.json. README.md, ROADMAP.md, docs/HANDOFF.md, art/ships/README.md and sound/README.md were read as context only.
- Excluded: `*.uid` and `*.import` files, which are Godot import metadata. Binary assets (png, jpg, icns, ogg, wav), because they are generated or authored media. `.godot/`, `.tools/` and `build/`, which are caches, toolchain and build output and are not committed.
- Languages and tests: GDScript (about 5,800 lines; main.gd and ui/hud.gd are about 1,350 lines each), Python 3 asset generators, a C++ offline sky baker, Godot shaders and POSIX sh. There is no unit-test framework. Verification has two paths. (1) `scripts/godot --headless -- --smoke-test` runs the scripted pilot in gameplay/smoke.gd through the full mission and prints SMOKE PASS or SMOKE FAIL. (2) `tests/audio/run.sh` exports a fixture app that loads sound/ and writes tests/audio/report.json. Nothing was run for this review; every finding comes from reading the code.
- Reviewers: IT, IE, IS and SV ran as Claude Sonnet 5.5 subagents. SE, SS, SO and CT ran as Codex GPT-6.2 Sol subagents at medium reasoning. Provider usage telemetry was not available, so each subagent was given one bounded lens. The orchestrator re-checked the high-severity claims against the source (WCR-001 to WCR-009).

## Issue tracking

Tracking issue: #5. Every entry belongs to exactly one GitHub issue, listed in the Index's Issue column. Dependencies between issues are GitHub's native blocked-by links, and #5 lists the parallel waves. Line numbers below refer to `f3ee7d1`. `main` has moved since (PR #3 merged the Xbox menu fix and `--menu-input-test`; PR #4 extracts flight), so re-locate code by name.

| Issue | Title | Findings |
|---|---|---|
| #6 | Motion-blur setting is ignored by HUD speedlines | WCR-008 |
| #7 | Audio fixture can't fail and misreports its stream count | WCR-009, WCR-007, WCR-048, WCR-107 |
| #8 | Target lock carries into the next wave | WCR-004 |
| #9 | Restart and retry leak state from the previous run | WCR-005, WCR-060 |
| #10 | HUD hints and prompts ignore remapped bindings | WCR-006, WCR-028 |
| #11 | Repeated HUD messages and toggle pulses are not shown | WCR-003, WCR-071 |
| #12 | Add a headless test harness and make the smoke pilot strict | WCR-068, WCR-049, WCR-061, WCR-027, WCR-083, WCR-084, WCR-076, WCR-072 |
| #13 | Typed enemy model: Fighter and Boss classes with state enums and stage/attack records | WCR-001, WCR-015, WCR-018, WCR-024, WCR-025, WCR-031, WCR-032, WCR-033, WCR-034, WCR-035, WCR-106, WCR-055, WCR-058, WCR-059 |
| #14 | Controls: typed action table and a single binding store | WCR-010, WCR-022, WCR-082, WCR-051 |
| #15 | Ship art: typed art objects, strict factory and attachment binding | WCR-012, WCR-023, WCR-040, WCR-041, WCR-100, WCR-101, WCR-066 |
| #16 | Audio: typed score catalog for cues, stems and phases | WCR-011, WCR-026, WCR-043, WCR-074, WCR-078, WCR-079, WCR-081, WCR-064 |
| #17 | Procedural geometry and offline asset pipelines: shared algorithms, validation and dead code | WCR-042, WCR-044, WCR-045, WCR-070, WCR-086, WCR-087, WCR-094, WCR-095, WCR-096, WCR-097, WCR-102, WCR-103, WCR-108, WCR-109, WCR-110, WCR-111, WCR-112, WCR-113, WCR-065, WCR-115, WCR-116 |
| #18 | Typed HUD state and one projection/layout model | WCR-002, WCR-019, WCR-037, WCR-069, WCR-080, WCR-088, WCR-092, WCR-093, WCR-098, WCR-099, WCR-062 |
| #19 | Game flow and settings as explicit state machines, menu rows as actions | WCR-014, WCR-017, WCR-105, WCR-050 |
| #20 | Mission data: survey object, wave table and timers | WCR-016, WCR-020, WCR-029, WCR-030, WCR-038, WCR-104, WCR-054, WCR-057 |
| #21 | Hardening: typed combat records, required wiring, collision proxies and export scripts | WCR-013, WCR-039, WCR-046, WCR-047, WCR-053, WCR-056, WCR-063, WCR-067, WCR-073, WCR-075, WCR-085, WCR-089, WCR-091, WCR-114 |
| #2 | Extract flight into its own module (PR #4) | WCR-021, WCR-036, WCR-052, WCR-077, WCR-090 |

## Lens status

| Lens | Status | Raw findings | Notes |
|---|---|---|---|
| Implicit types | completed | 8 | Claude. No coverage gaps. |
| Implicit events | completed | 3 | Claude. Python, C++, shader, shell and config files produced no grep hits and were not read line by line. |
| Illegal states | completed | 13 | Claude. Shaders and the Python and C++ generators hold no program state and were only scanned. |
| Sentinel values | completed | 10 | Claude. No coverage gaps. |
| Stringly-typed enums | completed | 24 | Codex. No coverage gaps. |
| Shared secrets | completed | 38 | Codex. No coverage gaps. |
| Speculative optionality | completed | 24 | Codex. No coverage gaps. |
| Characterization-test gaps | completed | 24 | Codex. No coverage gaps. |

## Summary

The dominant pattern is untyped records. Enemies, the HUD frame, ship art, bolts and mission stats are all string-keyed Dictionaries, and many tables (controls, the audio mix, boss stages, menus) are positional arrays whose meaning lives in row or column numbers. Most of the other lenses' findings follow from that: string modes and states, `{}` and `-1` sentinels, the same tuning number written in several places, and defaulting accessors that hide missing data. The riskiest area is main.gd together with ui/hud.gd. That is where the confirmed live bugs are: the motion-blur setting is ignored by the HUD speedlines (WCR-008), the target lock carries over into the next wave (WCR-004), a restarted mission opens with the ship still evolved (WCR-005), repeated messages are not shown (WCR-003), flight hints ignore remapped controls (WCR-006), and the audio fixture reports a false inventory and cannot fail (WCR-007, WCR-009). Recommended order: first fix the cheap, contained bugs (WCR-008, WCR-009, WCR-007, WCR-004). Then add the characterization tests listed as prerequisites (especially WCR-051, WCR-055, WCR-059, WCR-060 and WCR-062). Then do the type refactors (WCR-001, WCR-002, WCR-010, WCR-014, WCR-015), which close many medium and low entries at once.

| Severity | Count |
|---|---|
| High | 9 |
| Medium | 59 |
| Low | 48 |

## Index

| ID | Title | Severity | Confidence | Lenses | Primary location | Status | Issue |
|---|---|---|---|---|---|---|---|
| WCR-001 | One untyped Dictionary is the enemy record for fighters and the boss | high | Confirmed | IT, IS, SV | main.gd:762 | fixed (PR #36) | #13 |
| WCR-002 | `hud_data()` is a 35-key Dictionary read through defaulting accessors, and its keys have drifted | high | Confirmed | IT, SO | main.gd:1261 | open | #18 |
| WCR-003 | The HUD finds new messages by comparing strings, so a repeated message is never shown | high | Confirmed | IE, SV | ui/hud.gd:178 | fixed (PR #24) | #11 |
| WCR-004 | `locked` outlives its target, so the next wave is auto-locked | high | Confirmed | IS | main.gd:557 | fixed (PR #30) | #8 |
| WCR-005 | `reset_scene()` clears fields by hand and misses ship-art evolution state | high | Confirmed | IS | main.gd:441 | fixed (PR #31) | #9 |
| WCR-006 | Flight and pause hints hard-code default bindings | high | Confirmed | SS | ui/hud.gd:1352 | fixed (PR #25) | #10 |
| WCR-007 | The audio fixture's expected stream count is a separate constant and is wrong (37 vs 33) | high | Confirmed | SS | tests/audio/fixture/main.gd:84 | fixed (PR #27) | #7 |
| WCR-008 | The HUD reads the boolean motion-blur setting as a float, so speedlines ignore it | high | Confirmed | SO | ui/hud.gd:828 | fixed (PR #23) | #6 |
| WCR-009 | The audio fixture records failures but always exits 0 | high | Confirmed | CT | tests/audio/fixture/main.gd:150 | fixed (PR #27) | #7 |
| WCR-010 | The controls table is positional: magic row numbers, signed-int encoding, `apply(13)` | medium | Confirmed | IT, SE, SS, SV, IS | gameplay/controls.gd:5 | fixed (PR #37) | #14 |
| WCR-011 | Audio FX and MIX tables are positional arrays tied to stem order | medium | Confirmed | IT, SE, SS | sound/score.gd:11 | fixed (PR #39) | #16 |
| WCR-012 | Per-ship "art" Dictionary is an untyped record shared across files | medium | Confirmed | IT | art/models.gd:44 | fixed (PR #35) | #15 |
| WCR-013 | Bolts, sparks, obstacles, stats and beacons are anonymous Dictionaries | medium | Confirmed | IT | main.gd:1148 | open | #21 |
| WCR-014 | Game flow is an implicit string state machine over `mode`, `phase`, `options_from` | medium | Likely | IS, SE | main.gd:273 | open | #19 |
| WCR-015 | Boss state is stored twice: string `mode` plus `exposed`, `dying`, `ending` | medium | Confirmed | IS, SE | main.gd:1031 | fixed (PR #36) | #13 |
| WCR-016 | Beacon and leg progress is eight loose fields advanced together by hand | medium | Confirmed | IS | main.gd:89 | open | #20 |
| WCR-017 | Settings state is spread over several fields and `choose()` dispatches by row index | medium | Confirmed | IS, SE, SS, SV | main.gd:290 | open | #19 |
| WCR-018 | Boss plates, waves and stage counts are parallel tables and magic integers | medium | Confirmed | IS, SE, SS | main.gd:20 | fixed (PR #36) | #13 |
| WCR-019 | Off-screen or absent screen position is encoded as `Vector2(-1,-1)` | medium | Confirmed | SV, SS | main.gd:1256 | open | #18 |
| WCR-020 | `next_wave` and `gate_timer` use -1.0 to mean "not scheduled" | medium | Confirmed | SV | main.gd:86 | open | #20 |
| WCR-021 | Power presets depend on ordinals and display abbreviations | medium | Confirmed | SE, SS | main.gd:24 | open | #2 |
| WCR-022 | Flight action names are repeated strings across controls, main and smoke | medium | Confirmed | SE | gameplay/controls.gd:5 | fixed (PR #37) | #14 |
| WCR-023 | Ship kind tags are repeated strings, and an invalid kind builds an empty node | medium | Confirmed | SE, SO | art/models.gd:25 | fixed (PR #35) | #15 |
| WCR-024 | Fighter AI treats any non-`idle` state as aiming; the HUD requires `aim` | medium | Confirmed | SE | main.gd:909 | fixed (PR #36) | #13 |
| WCR-025 | Boss attack properties are spread across keyed lookups by attack name | medium | Confirmed | SE, SS | main.gd:941 | fixed (PR #36) | #13 |
| WCR-026 | Sound cue and phase typos are dropped silently | medium | Confirmed | SE, SO | sound/score.gd:135 | fixed (PR #39) | #16 |
| WCR-027 | Smoke stages accept unchecked transition names | medium | Confirmed | SE | gameplay/smoke.gd:75 | fixed (PR #26) | #12 |
| WCR-028 | Menu and rebind prompts repeat the input definitions | medium | Confirmed | SS | ui/hud.gd:688 | fixed (PR #25) | #10 |
| WCR-029 | The Veil Gate identity is tied to the third beacon | medium | Confirmed | SS | main.gd:219 | open | #20 |
| WCR-030 | Swarm total, wave schedule and formation encode the encounter separately | medium | Confirmed | SS | main.gd:746 | open | #20 |
| WCR-031 | Fighter aim-freeze cutoff 0.34 is written three times | medium | Confirmed | SS | main.gd:918 | fixed (PR #36) | #13 |
| WCR-032 | Boss aim-freeze cutoff 0.4 is written three times | medium | Confirmed | SS | main.gd:985 | fixed (PR #36) | #13 |
| WCR-033 | Fighter lead prediction repeats the bolt speed | medium | Confirmed | SS | main.gd:817 | fixed (PR #36) | #13 |
| WCR-034 | Boss lance follow-up shots repeat the opening shot's tuning | medium | Confirmed | SS | main.gd:957 | fixed (PR #36) | #13 |
| WCR-035 | Curtain centering uses a lane center separate from the lane count | medium | Confirmed | SS | main.gd:1014 | fixed (PR #36) | #13 |
| WCR-036 | Evade duration and cost each have two sources | medium | Confirmed | SS | main.gd:432 | open | #2 |
| WCR-037 | Target and waypoint projection repeat the edge policy in main and HUD | medium | Confirmed | SS | main.gd:1262 | open | #18 |
| WCR-038 | Beacon core visibility depends on child order | medium | Confirmed | SS | main.gd:720 | open | #20 |
| WCR-039 | Carrier collision proxies duplicate render geometry | medium | Confirmed | SS | art/world.gd:74 | open | #21 |
| WCR-040 | Evolved attachments are enumerated separately by builder and binder, and missing pivots are skipped | medium | Confirmed | SS, SO | art/ships/player_ship.gd:264 | fixed (PR #35) | #15 |
| WCR-041 | Cockpit screen roles are positional IDs shared with a shader fallback | medium | Confirmed | SS, SE | art/ships/cockpit.gd:101 | fixed (PR #35) | #15 |
| WCR-042 | Mesh placement and shading repeat geometry algorithms | medium | Confirmed | SS | art/ships/enemy_ship.gd:30 | fixed (PR #38) | #17 |
| WCR-043 | Generated audio inventory and tempo are defined separately in generators and runtime | medium | Confirmed | SS | sound/score.gd:9 | fixed (PR #39) | #16 |
| WCR-044 | Music progression splits chord and bass roots into parallel tables | medium | Confirmed | SS | sound/tools/music.py:9 | fixed (PR #38) | #17 |
| WCR-045 | Sky bake and shader independently encode the projection and sun | medium | Confirmed | SS | art/cosmos/heavens.gdshader:3 | fixed (PR #38) | #17 |
| WCR-046 | Export scripts and presets duplicate paths and version choices | medium | Confirmed | SS | scripts/export-mac.sh:5 | open | #21 |
| WCR-047 | Required game scripts are wired as optional components | medium | Confirmed | SO | main.gd:36 | open | #21 |
| WCR-048 | The audio bank can report ready with required assets missing | medium | Confirmed | SO | sound/score.gd:211 | fixed (PR #27) | #7 |
| WCR-049 | The mission pilot depends on the rules it is meant to check | medium | Confirmed | CT | gameplay/smoke.gd:343 | fixed (PR #26) | #12 |
| WCR-050 | Native input routing and menu navigation bypass the smoke assertions | medium | Confirmed | CT | gameplay/smoke.gd:157 | open | #19 |
| WCR-051 | Binding capture, conflicts and persistence have no round-trip test | medium | Confirmed | CT | gameplay/controls.gd:109 | fixed (PR #37) | #14 |
| WCR-052 | Flight and resource checks stop at control toggles | medium | Confirmed | CT | main.gd:540 | open | #2 |
| WCR-053 | Collision and obstacle contracts lack boundary tests | medium | Confirmed | CT | main.gd:609 | open | #21 |
| WCR-054 | Survey checks omit scan boundaries and fallback timing | medium | Confirmed | CT | main.gd:664 | open | #20 |
| WCR-055 | Target ranking and predictive aim have no independent oracle | medium | Confirmed | CT | main.gd:1109 | fixed (PR #36) | #13 |
| WCR-056 | Projectile sweep, expiry and removal order are untested | medium | Confirmed | CT | main.gd:1150 | open | #21 |
| WCR-057 | Wave pacing and symbiosis are checked only at boss entry | medium | Confirmed | CT | main.gd:643 | open | #20 |
| WCR-058 | Fighter attacks and evasion lack behavior-level tests | medium | Confirmed | CT | main.gd:900 | fixed (PR #36) | #13 |
| WCR-059 | Boss tests count milestones but not individual attack and armor rules | medium | Confirmed | CT | main.gd:1047 | fixed (PR #36) | #13 |
| WCR-060 | Retry and replay are checked before stale state can show | medium | Confirmed | CT | main.gd:441 | fixed (PR #31) | #9 |
| WCR-061 | Unknown or alternate smoke pilot profiles pass on either outcome | medium | Confirmed | CT, SE | gameplay/smoke.gd:149 | fixed (PR #26) | #12 |
| WCR-062 | HUD projection and layout have no geometric or visual assertions | medium | Confirmed | CT | ui/hud.gd:974 | open | #18 |
| WCR-063 | Camera and accessibility settings lack observable tests | medium | Confirmed | CT | main.gd:1237 | open | #21 |
| WCR-064 | Audio diagnostics depend on score internals and skip live mixing rules | medium | Confirmed | CT | tests/audio/fixture/main.gd:76 | fixed (PR #39) | #16 |
| WCR-065 | Shared mesh generation has no topology tests | medium | Confirmed | CT | art/ships/mesh_kit.gd:21 | fixed (PR #38) | #17 |
| WCR-066 | Ship animation and per-instance material contracts are untested | medium | Confirmed | CT | art/models.gd:58 | fixed (PR #35) | #15 |
| WCR-067 | Native export safety paths lack a regression fixture | medium | Confirmed | CT | scripts/export-mac.sh:15 | open | #21 |
| WCR-068 | Focused regression tests have no documented run command | medium | Confirmed | CT | README.md:85 | fixed (PR #26) | #12 |
| WCR-069 | HUD-internal positional tuples and string-keyed fade and meter state | low | Likely | IT, SE | ui/hud.gd:68 | open | #18 |
| WCR-070 | Procedural-art keyframe tables are indexed by magic column numbers | low | Likely | IT | art/ships/enemy_ship.gd:15 | fixed (PR #38) | #17 |
| WCR-071 | HUD derives evolved, drift and camera edges from boolean snapshots | low | Confirmed | IE | ui/hud.gd:166 | fixed (PR #24) | #11 |
| WCR-072 | Smoke test rebuilds "core exposed" edges by polling flags | low | Likely | IE | gameplay/smoke.gd:249 | fixed (PR #26) | #12 |
| WCR-073 | Cockpit view is three variables kept in sync by hand | low | Confirmed | IS | main.gd:419 | open | #21 |
| WCR-074 | Score `phase` means "requested", and per-stem state is parallel arrays | low | Smell | IS | sound/score.gd:113 | fixed (PR #39) | #16 |
| WCR-075 | Bolt nodes are listed in main but owned by `fx` | low | Smell | IS | main.gd:453 | open | #21 |
| WCR-076 | The smoke pilot stage machine sets paired fields in different places | low | Smell | IS | gameplay/smoke.gd:156 | fixed (PR #26) | #12 |
| WCR-077 | `hurt`, `dodge` and `ending` countdowns double as state flags | low | Confirmed | SV | main.gd:1213 | open | #2 |
| WCR-078 | Silence is the in-band value -60 dB, and 0.0 means "disabled" in FX rows | low | Likely | SV | sound/score.gd:255 | fixed (PR #39) | #16 |
| WCR-079 | Empty string means "unset" in the score and smoke state | low | Confirmed | SV | sound/score.gd:225 | fixed (PR #39) | #16 |
| WCR-080 | Magic "long ago" timestamps (99.0) and a placeholder divisor (`leg_start := 1.0`) | low | Likely | SV | ui/hud.gd:85 | open | #18 |
| WCR-081 | `cue()` uses `Vector3.INF` to mean "no position" | low | Confirmed | SV | main.gd:247 | fixed (PR #39) | #16 |
| WCR-082 | Controller labels rely on engine enum ordinals | low | Confirmed | SE | gameplay/controls.gd:98 | fixed (PR #37) | #14 |
| WCR-083 | Unmatched smoke styles release all controls | low | Confirmed | SE | gameplay/smoke.gd:317 | fixed (PR #26) | #12 |
| WCR-084 | Smoke checkpoint names are repeated across guards and timing overrides | low | Confirmed | SE | gameplay/smoke.gd:187 | fixed (PR #26) | #12 |
| WCR-085 | Burst mesh selection treats unknown kinds as spheres | low | Confirmed | SE | gameplay/effects.gd:12 | open | #21 |
| WCR-086 | The stinger generator maps every non-victory value to defeat | low | Confirmed | SE | sound/tools/music.py:315 | fixed (PR #38) | #17 |
| WCR-087 | Choir vowel selection repeats closed preset names | low | Confirmed | SE | sound/tools/music.py:278 | fixed (PR #38) | #17 |
| WCR-088 | HUD keycap text doubles as a drawing command | low | Confirmed | SE | ui/hud.gd:431 | open | #18 |
| WCR-089 | Combat orientation repeats the pole fallback in five places | low | Confirmed | SS | main.gd:813 | open | #21 |
| WCR-090 | Initialization and updates repeat the same flight baseline values | low | Confirmed | SS | main.gd:144 | open | #2 |
| WCR-091 | Effect envelopes repeat their own dimensions and lifetimes | low | Confirmed | SS | gameplay/effects.gd:53 | open | #21 |
| WCR-092 | HUD layout measures with values separate from the drawing | low | Confirmed | SS | ui/hud.gd:568 | open | #18 |
| WCR-093 | HUD defaults spell the mission identity and shield-down threshold separately | low | Confirmed | SS | ui/hud.gd:667 | open | #18 |
| WCR-094 | Procedural sampling counts are repeated in dependent formulas | low | Confirmed | SS | art/ships/boss_ship.gd:149 | fixed (PR #38) | #17 |
| WCR-095 | Offline sky dimensions are repeated in lattice and moon math | low | Confirmed | SS | art/cosmos/source/vault.cpp:31 | fixed (PR #38) | #17 |
| WCR-096 | Carrier texture channels and asset names are matched by hand | low | Confirmed | SS | art/cosmos/source/panelling.py:15 | fixed (PR #38) | #17 |
| WCR-097 | App icon boundaries and output scale have separate sources | low | Confirmed | SS | art/brand/build_icon.py:14 | fixed (PR #38) | #17 |
| WCR-098 | The HUD's required drawing control is guarded twice | low | Confirmed | SO | ui/hud.gd:190 | open | #18 |
| WCR-099 | Menu rendering parses two row formats the game never sends | low | Confirmed | SO | ui/hud.gd:585 | open | #18 |
| WCR-100 | The template cache treats owned nodes as possibly freed | low | Confirmed | SO | art/models.gd:73 | fixed (PR #35) | #15 |
| WCR-101 | Boss reveal and enemy damage flash read metadata that nothing writes | low | Confirmed | SO | art/models.gd:11 | fixed (PR #35) | #15 |
| WCR-102 | Mesh builders accept incomplete geometry as a silent no-op | low | Confirmed | SO | art/ships/mesh_kit.gd:55 | fixed (PR #38) | #17 |
| WCR-103 | Ship mesh helpers expose topology and callback options with no callers | low | Confirmed | SO | art/ships/mesh_kit.gd:81 | fixed (PR #38) | #17 |
| WCR-104 | Impossible survey states silently skip beacon work | low | Confirmed | SO | main.gd:219 | open | #20 |
| WCR-105 | Input treats menu rows as possibly absent in valid menu modes | low | Confirmed | SO | main.gd:394 | open | #19 |
| WCR-106 | Boss death cleanup guards a telegraph line that must exist | low | Confirmed | SO | main.gd:1099 | fixed (PR #36) | #13 |
| WCR-107 | Audio setup probes for types fixed by the project | low | Confirmed | SO | sound/score.gd:172 | fixed (PR #27) | #7 |
| WCR-108 | Offline filter sweep silently falls back to a static filter | low | Confirmed | SO | sound/tools/dsp.py:36 | fixed (PR #38) | #17 |
| WCR-109 | Pad voicing contains a permanently disabled alternate (`if False`) | low | Confirmed | SO | sound/tools/music.py:102 | fixed (PR #38) | #17 |
| WCR-110 | Brass phrases have an unused beat argument and a dead interval | low | Confirmed | SO | sound/tools/music.py:241 | fixed (PR #38) | #17 |
| WCR-111 | The stinger generator computes a disabled, unused fade | low | Confirmed | SO | sound/tools/music.py:341 | fixed (PR #38) | #17 |
| WCR-112 | Player-shot modulation keeps an unreachable phase formula | low | Confirmed | SO | sound/tools/sfx.py:22 | fixed (PR #38) | #17 |
| WCR-113 | Evolution impact keeps a discarded alternate waveform | low | Confirmed | SO | sound/tools/sfx.py:81 | fixed (PR #38) | #17 |
| WCR-114 | Effect lifetime and cleanup lack direct tests | low | Confirmed | CT | gameplay/effects.gd:66 | open | #21 |
| WCR-115 | Offline art generation and shader sampling share untested formats | low | Confirmed | CT | art/cosmos/source/bake.py:9 | fixed (PR #38) | #17 |
| WCR-116 | Offline DSP changes bypass both verification paths | low | Confirmed | CT | sound/tools/dsp.py:7 | fixed (PR #38) | #17 |

## Findings

### WCR-001: One untyped Dictionary is the enemy record for fighters and the boss

- Status: fixed (PR #36)
- Issue: #13
- Severity: high
- Confidence: Confirmed
- Lens: Implicit types
- Also reported by: IS-3 (Illegal states), SV-3 (Sentinel values)
- Depends on: WCR-055, WCR-058, WCR-059
- Locations:
  - main.gd:762-766 (the only constructor), main.gd:781 (`enemy.halo` added for bosses only)
  - main.gd:821, 838, 853, 900-1128 (`fighter_brain`, `boss_brain`, `fire_boss`, `open_core`, `hit_boss`, `dying`, `nearest_target`, `intercept`), main.gd:953-956, 1070 (`foe.halo`), main.gd:1167-1179 (`hit`), main.gd:1268-1327 (`hud_data`), main.gd:806
  - main.gd:75, 455, 557, 568, 1073, 1134, 1191, 1281 (`target := {}` and `is_empty()` guards); main.gd:1109-1122 (`nearest_target` returns `{}` for none)
  - gameplay/smoke.gd:233, 237-262, 277, 350-370 (`game.enemies[0].hp`, `boss.exposed`, `boss.mode`, `var boss: Dictionary = {}`)
- Evidence: `var enemy := {"node":…, "boss":…, "hp":…, "max_hp":…, "vel":…, "state":"idle", "aim_t":0.0, …, "exposed":false, "mode":"enter", "mode_t":4.5, "stage":0, "attack":"", "dying":0.0, …}` holds 28 keys. Fighter-only keys are `state, aim_t, point, burst, burst_t, index, react, slide`. Boss-only keys are `mode, mode_t, stage, step, attack, exposed, halo, dying, calm`. Every brain takes `foe: Dictionary`. `{}` means "no target", and `foe == target` compares by value.
- Impact: A misspelled key is a runtime error that only fires when its branch runs, and boss branches run only at the end of the mission. `foe.halo` crashes on a fighter. Each kind carries the other's dead fields, and `mode == "dying"` is checked on fighters, where it is always false. A missed `is_empty()` guard on `{}` crashes. Adding an enemy type means copying the 28-key literal.
- Fix direction: Add `class Foe extends RefCounted` with shared typed fields (`node`, `hp`, `max_hp`, `vel`, `radius`, `line`), plus `Fighter` and `Boss` subclasses that hold only their own fields and their own state enum. Build them through factories. Retype `enemies: Array[Foe]`, `target: Foe` (null means none) and every `foe: Dictionary` parameter. Compare by reference.
- Acceptance check: `grep -n 'foe: Dictionary\|target.is_empty()' main.gd` returns nothing. A misspelled field is a parse error. `scripts/godot --headless -- --smoke-test` prints SMOKE PASS.

### WCR-002: `hud_data()` is a 35-key Dictionary read through defaulting accessors, and its keys have drifted

- Status: open
- Issue: #18
- Severity: high
- Confidence: Confirmed
- Lens: Implicit types
- Also reported by: SO-3 (Speculative optionality), SO-4 (Speculative optionality)
- Depends on: WCR-062
- Locations:
  - main.gd:1261-1337 (writer, including nested `targets` at 1279 and `waypoint` at 1307)
  - ui/hud.gd:8-11 (documents optional keys), 130-156 (`_f/_b/_s/_v2` accessors), 159-199 (`present`), 228-281, 561-564, 667, 727, 735, 757, 760, 764, 825-828, 849, 893-904, 920-935, 975-984, 1044-1067, 1069-1083, 1102-1103, 1119-1120, 1194-1259, 1323-1335
- Evidence: The HUD reads keys that main.gd never writes: `location` and `mission` (always the defaults "ANGELUS REACH" and "FIRST LIGHT"), `boss_name`, `heading` (`if _d.has("heading")` never fires) and `vel_marker` (resolves to the viewport center). main.gd writes keys the HUD never reads: `time`, `pad`, `damage`, `locked`, `mapping`, `shake`. Every read goes through `_d.get(k, default)` with an `is float/int` check, and nested entries use `tv.get("k", default)` with `is Dictionary` guards.
- Impact: The HUD cannot tell a missing key from a default value. A misspelled key at the producer silently shows a default: full hull, BAL power, a centered marker or an empty menu. The unreachable velocity marker can draw a flight-vector symbol at the center that has nothing to do with real velocity. Every new field needs matching spelling, type and default in two files, with no compiler help. This is also the root of WCR-008.
- Fix direction: Add `class HudState extends RefCounted` with typed fields, plus nested `HudTarget` and `HudWaypoint` (waypoint nullable). Build it in `hud_data()` and pass it to `hud.present(state)`. Delete the `_f/_b/_s/_v2` accessors. Drop the keys nobody reads. Either give `location`, `mission`, `boss_name`, `heading` and `vel_marker` a real producer or delete their reads.
- Acceptance check: `present()` takes a `HudState`. `grep -n '_d.get(\|_s("\|_f("' ui/hud.gd` returns nothing. The menu, flight, pause, boss and result screens draw as before, and the smoke test passes.

### WCR-003: The HUD finds new messages by comparing strings, so a repeated message is never shown

- Status: fixed (PR #24)
- Issue: #11
- Severity: high
- Confidence: Confirmed
- Lens: Implicit events
- Also reported by: SV-8 (Sentinel values), message portion only. The score and smoke parts of SV-8 are WCR-079.
- Depends on: WCR-062
- Locations:
  - ui/hud.gd:81-83, 178-183 (`if msg != _msg: _msg = msg; _msg_age = 0.0 …`), ui/hud.gd:1275-1279
  - main.gd:251-253 (`announce`), main.gd:430 ("Manual tracking"), main.gd:515 ("Kestrel flight, clear to launch."), main.gd:476 and 1229 (`message_time = 0.0` but `message` is not cleared), main.gd:1332
  - gameplay/smoke.gd:206 (`game.message.contains("Off course")`)
- Evidence: `announce()` sets `message` and `message_time` and emits nothing. The HUD restarts its slide-in only when the text differs from the last text it saw.
- Impact: This bug is live. With no enemies alive, pressing Tab announces "Manual tracking" each time, but after the first message fades a second press shows nothing. After a restart, the re-announced launch line is treated as already shown. The repeating "Off course" reminder does not replay its entrance. If two announcements land in one frame, only the last one is seen. The message duration is split across two clocks (`message_time` and `_msg_age`).
- Fix direction: Add `signal message_posted(text, duration)` on the game, or call `hud.announce(text, duration)` from `announce()`. Reset `_msg`, `_msg_age` and the duration in the handler. Drop `message` and `message_time` from the HUD snapshot, or keep them only for drawing. Clear `message` in `reset_scene()`. Update smoke.gd:206 to use the signal or the new API.
- Acceptance check: With no enemies alive, press Tab twice more than 5 s apart, and "Manual tracking" slides in both times. Restart twice, and the launch line shows each time.

### WCR-004: `locked` outlives its target, so the next wave is auto-locked

- Status: fixed (PR #30)
- Issue: #8
- Severity: high
- Confidence: Confirmed
- Lens: Illegal states
- Also reported by: none
- Depends on: WCR-055
- Locations:
  - main.gd:74-75 (`locked`, `target`), main.gd:426-430 (Tab toggle), main.gd:557 (`if not locked or target.is_empty(): target = nearest_target(locked)`), main.gd:568-571 (steering assist), main.gd:784 (spawn sets `target`), main.gd:1191 (`hit()` clears `target` but not `locked`), main.gd:461, 1072, 1228 (the only places `locked` is cleared)
- Evidence: Kill the last fighter of a wave while locked. `hit()` sets `target = {}` and leaves `locked == true`. `spawn_wave()` assigns `target = nearest_target()`, and on the next step `locked and not target.is_empty()` adds `Vector2(yaw, pitch) * 1.9` of steering toward the new enemy.
- Impact: This bug is live. Waves 2 and 3 start with the player's aim pulled onto a new enemy the player never locked. No announcement plays, and the HUD's "locked" state disagrees with what the player did.
- Fix direction: Replace the pair with one nullable `lock_target` (null means unlocked). Clear it when that target dies, or set `locked = false` in `hit()` when the locked target dies.
- Acceptance check: Lock a target, kill the last fighter and let the next wave spawn. No steering assist is applied, and `hud_data().locked` is false until Tab is pressed again. The smoke target-lock and lock-release checks still pass.

### WCR-005: `reset_scene()` clears fields by hand and misses ship-art evolution state

- Status: fixed (PR #31)
- Issue: #9
- Severity: high
- Confidence: Confirmed (the art `ev` carry-over); Likely (the other fields)
- Lens: Illegal states
- Also reported by: none
- Depends on: WCR-060, WCR-066
- Locations:
  - main.gd:441-496 (`reset_scene`), main.gd:457-462 (`evolved = false`; the art Dictionary is untouched)
  - art/ships/player_ship.gd:310-318, art/ships/cockpit.gd:174-180 (`art["ev"]`, `art["thr"]`, `art["t"]` seeded only on the first call)
  - main.gd:142, 149 (player and cockpit ships are built once in `_ready`)
  - main.gd:50 (`message`), 69 (`dodge_dir`), 71 (`barrel`), 81 (`shard_time`), 84 (`rng`): none of these are reset
- Evidence: `var ev := move_toward(float(art.get("ev", 1.0 if evolved else 0.0)), 1.0 if evolved else 0.0, dt * 0.45)`. The smoothed value lives in the ship's `vesper_art` metadata and survives a reset.
- Impact: This bug is live. Evolve, then Restart mission or retry after defeat. The new mission opens with the ship fully evolved and un-evolves over about 2.2 s while the HUD says DORMANT. `rng` is never reseeded, so replays cannot reproduce boss patterns. `barrel` changes the first shot from run to run, and stale `message` text feeds WCR-003.
- Fix direction: Build fresh run state instead of clearing it: `run = RunState.new()` holding `evolved`, `hull`, `shield`, `energy` and the rest. Give ship art an explicit reset, or snap `art["ev"]` to the target when a run starts. Reseed `rng` per run if reproducible replays are wanted.
- Acceptance check: Evolve, pause and Restart mission. In the first frame after launch, `exterior`'s `art["ev"]` is 0 and the ship looks unevolved. Adding a run field needs no `reset_scene` edit.

### WCR-006: Flight and pause hints hard-code default bindings

- Status: fixed (PR #25)
- Issue: #10
- Severity: high
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-051, WCR-010
- Locations:
  - gameplay/controls.gd:5-15, 26-30, 64-77, 87-107, 135-145 (live binding table and labels)
  - ui/hud.gd:698-705 (pause card keycaps), ui/hud.gd:1352-1367 (flight hint pages)
  - main.gd:1329-1337 (the HUD snapshot carries no binding labels)
- Evidence: The controls page reads the current binding events. The pause card and flight hints each keep their own list of default keycaps, such as LMB for Fire.
- Impact: This bug is live. Rebind Fire or Evade, or load saved remaps, and both HUD surfaces still tell the pilot to press the default keys. Remappable input is a milestone requirement, so wrong on-screen prompts break it.
- Fix direction: Define hint groups by action ID and get each label from `controls.label_for()` on the active binding, including composite hints for aiming. Pass the labels in the HUD state.
- Acceptance check: Rebind Fire and Evade, restart, and check that the controls page, pause card and combat hints all show the new keys.

### WCR-007: The audio fixture's expected stream count is a separate constant and is wrong (37 vs 33)

- Status: fixed (PR #27)
- Issue: #7
- Severity: high
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: none (land with WCR-009, so that a mismatch fails the run)
- Locations:
  - tests/audio/fixture/main.gd:84 (`out["streams_expected"] = 12 + 2 + 3*5 + 2 + 1 + 1 + 1 + 1 + 1 + 1`), tests/audio/fixture/main.gd:3 (its own copy of `STEMS`), 83-98, 131-134
  - tests/audio/report.json:284-285 (`"streams_expected": 37`, `"streams_loaded": 33`)
  - sound/score.gd:12, 23, 26-37, 70-76, 211-221 (the real catalog)
- Evidence: The committed report shows 37 expected and 33 loaded with `missing: []`. 33 is correct: 12 stems, 2 stingers and 19 effects. The fixture also uses its copy of the stem list to index `score._players`.
- Impact: The committed report shows a false inventory mismatch, so anyone reading it cannot tell whether audio is broken. If the runtime stems are reordered, the fixture credits a loop result to the wrong stem.
- Fix direction: Derive the expected filenames and count from `score.STEMS`, `score.FX` and `score.STINGER`, or better, from a public `score.catalog()`. Look up players by stem ID instead of the fixture's own list.
- Acceptance check: Rerun `tests/audio/run.sh`. `streams_expected == streams_loaded`, and the fixture file no longer declares `STEMS`.

### WCR-008: The HUD reads the boolean motion-blur setting as a float, so speedlines ignore it

- Status: fixed (PR #23)
- Issue: #6
- Severity: high
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none (IT-2 noted the bool-to-float coercion; see WCR-002)
- Depends on: WCR-063
- Locations:
  - ui/hud.gd:828-829 (`if _b("boosting") and _f("blur", 1.0) > 0.05:` and `_draw_speedlines(cen, a * _f("blur", 1.0) * …)`)
  - ui/hud.gd:130-134 (`_f` returns the default unless the value is float or int)
  - main.gd:1335 (`"blur": controls.settings.blur`, a bool), gameplay/controls.gd:20, main.gd:337, main.gd:1238
- Evidence: `blur` is a bool. `_f` accepts only float or int, so it returns the default `1.0` for both true and false.
- Impact: This bug is live. With Motion blur Off, the scene's radial blur turns off but the HUD speedlines still draw at full intensity during boost. AGENTS.md requires motion blur to be adjustable.
- Fix direction: Gate speedlines with `_b("blur")`, or with the typed field once WCR-002 lands. Compute the intensity separately from the preference.
- Acceptance check: Boost with Motion blur Off and see neither radial blur nor speedlines. Turn it On and both return.

### WCR-009: The audio fixture records failures but always exits 0

- Status: fixed (PR #27)
- Issue: #7
- Severity: high
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - tests/audio/fixture/main.gd:7, 27, 61, 76, 128, 145, 150 (`get_tree().quit(0)`)
  - tests/audio/run.sh:10-11 (`--quit-after 100000`, then copies a fixed user-data report path)
  - tests/audio/report.json:2
- Evidence: Readiness, missing resources, clipping, non-finite samples, silence and loop failures are written to the report, but the run still ends with `quit(0)`. The shell copies `audio_report.json` from user data without clearing an older copy first.
- Impact: A run with a broken loop or a silent capture exits successfully. If the frame limit hits before the report is written, the script copies a stale report from an earlier run. This is the only audio test, and it cannot fail.
- Fix direction: Delete any old report before running. Derive the exit code from explicit checks (ready, required streams present, loops wrap, capture finite and non-silent). Have run.sh fail if no fresh report appears.
- Acceptance check: Disable one stem's loop and `tests/audio/run.sh` returns nonzero. Block report generation while an old report exists and the script still fails. A healthy run writes a fresh report and returns 0.

### WCR-010: The controls table is positional: magic row numbers, signed-int encoding, `apply(13)`

- Status: fixed (PR #37)
- Issue: #14
- Severity: medium
- Confidence: Confirmed
- Lens: Implicit types
- Also reported by: SE-4 (Stringly-typed enums), SS-2 (Shared secrets), SS-3 (Shared secrets), SV-6 (Sentinel values), IS-10 (Illegal states)
- Depends on: WCR-051
- Locations:
  - gameplay/controls.gd:5-19 (`ACTIONS` rows `[name, label, key, pad]`, `AXIS_ROWS = [0, 1, 2, 3, 8, 9, 10, 11, 12, 13]`)
  - gameplay/controls.gd:21, 32-62 (`reset_controls`: `value < 0` means mouse button, `absi(value)-1` is the axis and `signi` its direction), 59-60 and 142 (`apply(13)`), 64-84, 90-91, 106, 109-145 (`bindings[i][slot]`, where slot 0 is keyboard and 1 is pad)
  - main.gd:318-323
- Evidence: `["fire", "Fire", -MOUSE_BUTTON_LEFT, 6]` and `["ahead", "Thrust", KEY_W, -2]`. Whether the pad value is an axis or a button depends on the row number being in `AXIS_ROWS`. The boost B-key fallback is refreshed by `apply(13)`. Every `bindings` write must be followed by `apply(i)` and `apply(13)` to keep InputMap in sync.
- Impact: Inserting or reordering a row decodes a stick direction as a button (or the reverse), and moves the boost fallback refresh onto another action, so B stays on Boost after another action claims it. A new binding write path that forgets `apply()` leaves the UI and InputMap disagreeing. Slot and column meanings are documented only in a comment.
- Fix direction: Make an inner `class Action` with `name`, `label`, `key_event` and `pad_event` (an explicit event kind, code and direction). Derive axis handling from the event kind. Find boost by name. Make `bindings` the only store and rebuild InputMap from it in one `rebuild_input_map()` after every change.
- Acceptance check: `grep -n 'apply(13)\|AXIS_ROWS' gameplay/controls.gd` returns nothing. Shuffle two `ACTIONS` rows: the default pad events, the boost B fallback, Rebind, Defaults and loading `user://flight.cfg` all still work.

### WCR-011: Audio FX and MIX tables are positional arrays tied to stem order

- Status: fixed (PR #39)
- Issue: #16
- Severity: medium
- Confidence: Confirmed
- Lens: Implicit types
- Also reported by: SE-13 (Stringly-typed enums), SS-31 (Shared secrets)
- Depends on: WCR-064, WCR-009
- Locations:
  - sound/score.gd:11-23 (`MIX` rows are 12 floats parallel to `STEMS`; `FADE` is a separate table keyed by the same phases), 26-36 (`FX` rows `[names, volume_db, unit_size, cooldown, jitter, duck]`), 57, 115-128, 139-161 (`d[0]`…`d[5]`), 198-204, 211-254 (`m[i]` by stem position; player 0 is the clock), 289-297
  - tests/audio/fixture/main.gd:3 (second copy of `STEMS`), 83-97, 103-126, 131-145 (`score._streams`, `score._players`, `score._music_ready`, `score.FX[k][0]`)
- Evidence: The only schema for `FX` is a comment. `MIX` is correct only while each row has exactly `STEMS.size()` entries in `STEMS` order. The pad clock is "index 0".
- Impact: Reordering or adding a stem silently routes mix levels to the wrong instruments or changes the clock stem. A short `MIX` row fails only at `_apply` for that phase. Adding a phase to `MIX` without `FADE` fails at `FADE[p]`. The fixture is coupled to private fields and to its own stem order.
- Fix direction: Make `FX` a table of `class SfxSpec`. Key mix levels by stem ID, and give each phase one record with its mix, fade, beat policy and optional stinger. Name the clock stem explicitly. Give score.gd a public query API for the fixture.
- Acceptance check: `grep -n 'd\[[0-5]\]\|MIX\[' sound/score.gd` returns nothing. Reorder `STEMS` and every phase still mixes the same instruments on the pad clock. The fixture touches no `_`-prefixed score members, and `tests/audio/run.sh` reports `missing: []`.

### WCR-012: Per-ship "art" Dictionary is an untyped record shared across files

- Status: fixed (PR #35)
- Issue: #15
- Severity: medium
- Confidence: Confirmed
- Lens: Implicit types
- Also reported by: none
- Depends on: WCR-066
- Locations:
  - art/models.gd:44-69 (`ship.set_meta("vesper_art", art)`, dispatch on `art.get("kind", "")`)
  - art/ships/player_ship.gd:313-370, art/ships/cockpit.gd:161-200, art/ships/enemy_ship.gd:209-225, art/ships/boss_ship.gd:253-291
- Evidence: `bind()` returns `{"kind": "enemy", "body": …, "plume": …, "phase": ph}`. `animate()` later adds `t`, `thr`, `ev` and `t0` to the same Dictionary, and uses `art.get("t", time)` and `art.has("t0")` to detect the first call. The smoothing block is copied between player_ship.gd:313-318 and cockpit.gd:175-180.
- Impact: Four key sets have to match between `bind()` and `animate()` by hand. A typo crashes on the first animated frame for that ship. Animation state hidden in the Dictionary is part of why WCR-005 survives a reset.
- Fix direction: Make typed classes (`PlayerArt`, `CockpitArt`, `EnemyArt`, `BossArt`) on a shared `ShipArt` base with declared node references, smoothing state, `animate()` and `reset()`. Dispatch through the object instead of matching on `kind`.
- Acceptance check: `grep -n 'art\["\|art.get(' art/` returns nothing. `animate_ship` has no `match` on kind strings. Ships animate in both cameras, and the smoke test passes.

### WCR-013: Bolts, sparks, obstacles, stats and beacons are anonymous Dictionaries

- Status: open
- Issue: #21
- Severity: medium
- Confidence: Confirmed
- Lens: Implicit types
- Also reported by: none
- Depends on: WCR-056, WCR-053
- Locations:
  - main.gd:1148 (bolt writer), 1152-1175 (readers)
  - gameplay/effects.gd:57, 63-64 (spark writers), 66-80
  - art/world.gd:6, 71-82, 133; main.gd:79, 113-114, 623 (obstacles `pos, radius`)
  - main.gd:494 (`stats` literal), 690, 698, 915, 930, 981, 1035, 1053, 1081, 1215, 1217; gameplay/smoke.gd:152, 210, 244, 259-280
  - main.gd:11-13 (`BEACONS`), read at 517, 669, 713, 1300-1307 and gameplay/smoke.gd:322
- Evidence: `bolts.append({"node":…, "v":…, "hostile":…, "damage":…, "life":…})` is read as `bolt.v` and `bolt.life`. `stats` keys (`telegraphs`, `dodged`, `exposures`, `ruptures`, `deflected`, …) are mutated field by field, and smoke assertions read them. `world` is untyped and reached through `has_method`.
- Impact: A new field, or a typo in a rarely hit stat branch, fails only at runtime. Because the smoke test reads `stats` keys, those keys act as a hidden public interface.
- Fix direction: Make small typed classes: `Bolt`, `Spark`, `Obstacle`, `MissionStats` (int fields) and `Beacon`. Type `world` as its script class.
- Acceptance check: A misspelled field on any of these records is a parse error. `grep -n 'stats = {' main.gd` returns nothing. The smoke output is unchanged.

### WCR-014: Game flow is an implicit string state machine over `mode`, `phase`, `options_from`

- Status: open
- Issue: #19
- Severity: medium
- Confidence: Likely
- Lens: Illegal states
- Also reported by: SE-1 (Stringly-typed enums)
- Depends on: WCR-050
- Locations:
  - main.gd:42-46, 83 (fields), 255-257 (`flying()`), 273-288 (`set_mode`, `change_phase`; `world_paused` derivation at 278), 299-312, 334-361, 500-505, 526-528 (a second pause derivation), 588, 644, 673, 750, 795, 1235-1239, 1287-1329
  - ui/hud.gd:52-53 (`HUD_MODES`, `LIST_MODES`), 70-71, 160-165, 185-205, 228-254 (a third pause derivation at 233), 747, 816-835, 976, 1070, 1131, 1329, 1352-1371
  - sound/score.gd:14-23, 40, 52-53, 113-133, 225-228, 249-260, 283-288; gameplay/smoke.gd:136, 149-157, 170, 183, 215, 229, 258-288; tests/audio/fixture/main.gd:61-74, 103-130
- Evidence: `change_phase(next)` stores one unchecked string as both `phase` and `mode`. "World paused" is derived three ways: `mode == "paused" or (mode == "options" and options_from == "paused")` in two places in main.gd, and the HUD infers it from `phase` because it is never told `options_from`. The flying-mode list is written in both `flying()` and `HUD_MODES`.
- Impact: No wrong state is reachable today. Adding an overlay that can open Settings (photo mode, a debrief, Settings from the victory screen) means editing every derivation, `world_paused`, the HUD lists and the `back()` ladder. A missed site leaves the world simulating under the pause menu. A misspelled phase leaves the player with no flight input or menu rows while the score keeps its old phase.
- Fix direction: Make a `Phase` enum (MENU, FLIGHT, COMBAT, BOSS, VICTORY, DEFEAT) plus an `Overlay` enum (NONE, PAUSED, SETTINGS) with one `resume_to`. Keep `is_paused()` and `flying()` as the only derivations, pass them to the HUD as booleans, and route every transition through one function. Convert to strings only at the score and report boundary.
- Acceptance check: `grep -n 'options_from == "paused"'` shows at most one hit. hud.gd has no literal mode lists. Pause, settings, resume, restart, victory and defeat work in the smoke run. An invalid phase is rejected before gameplay state changes.

### WCR-015: Boss state is stored twice: string `mode` plus `exposed`, `dying`, `ending`

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Illegal states
- Also reported by: SE-8 (Stringly-typed enums)
- Depends on: WCR-059, WCR-001
- Locations:
  - main.gd:762-766 (initial `exposed:false`, `mode:"enter"`, `dying:0.0`), 853-855, 964-996 (`boss_brain`; no default branch), 1028-1038 (`open_core`), 1040-1045 (`close_core`), 1048-1049, 1059-1084 (`hit_boss` floor branch), 1086-1107 (`dying()`), 1113, 1213 (`damage` checks `ending > 0.0`), 954-956 and 1070 (halo visibility set in two places), 1321-1328
  - gameplay/smoke.gd:239, 242, 245, 376
- Evidence: `exposed` always equals `mode == "exposed"` but is written separately at four sites. `ending > 0` means "a boss is in mode dying" and is copied from `foe.dying` at two sites. The modes `enter`, `recover`, `tele`, `exposed`, `stagger` and `dying` are bare strings repeated in the AI, damage handling, HUD and smoke.
- Impact: If one `exposed = false` is dropped or reordered in `hit_boss`, a staggered boss keeps `exposed == true`, skips armor deflection and still shows "CORE OPEN". A typo such as `"tele"` gives the AI no matching branch and drops the HUD warning. `ending` and `foe.dying` drift if `dying()` is skipped by an early return in `step()`.
- Fix direction: Use one `Boss.state` enum with explicit transitions and a diagnostic for unknown states. Make `exposed` a derived read. Keep the dying countdown inside the DYING state, and replace the `ending` float with an `is_boss_dying()` helper.
- Acceptance check: `grep -nE '\.exposed =' main.gd` shows no writes, and `ending` is gone or read-only. Smoke "armor deflects fire", `ruptures == 2` and `exposures >= 3` still pass.

### WCR-016: Beacon and leg progress is eight loose fields advanced together by hand

- Status: open
- Issue: #20
- Severity: medium
- Confidence: Confirmed
- Lens: Illegal states
- Also reported by: none
- Depends on: WCR-054
- Locations:
  - main.gd:89-97 (`leg`, `leg_time`, `leg_start`, `scan`, `guide`, `guide_note`, `briefed`, `gate_timer`), 485-493 (reset), 503-517 (`launch`), 219-230 (`place_beacon`), 664-714 (`navigate`, `complete_leg`), 716-727 (`pulse_beacon`), 789 (`update_squad`), 1288-1308 (`hud_data`)
  - the `leg >= BEACONS.size()` test is repeated at main.gd:220, 677, 704, 720, 724, 789, 1290
- Evidence: Advancing a leg means setting `leg`, `leg_time = 0`, `scan = 0`, `guide = false` and `leg_start`, then calling `place_beacon()`. `complete_leg` does all of it, and `launch()` does half by hand. `complete_leg` resets `guide` but not `guide_note`.
- Impact: This is a stale-state bug in an edge case. After a "Follow the Kestrels" prompt, `guide_note` stays up to 9 s in the future. If the next leg goes astray inside that window, the guidance announcement is suppressed. Adding a fourth beacon or a branching survey means touching every site above.
- Fix direction: Make one `Survey` object (`index`, `elapsed`, `start_dist`, `scan`, `guided`, `next_note`) built fresh in `advance_leg()`, with `is_gate_leg()` and `done()` helpers. `reset_scene` replaces the object.
- Acceptance check: `complete_leg` and `launch` each make one call to advance or start the survey. A guided leg followed immediately by an astray leg re-announces guidance.

### WCR-017: Settings state is spread over several fields and `choose()` dispatches by row index

- Status: open
- Issue: #19
- Severity: medium
- Confidence: Confirmed
- Lens: Illegal states
- Also reported by: SE-6 (Stringly-typed enums), SS-4 (Shared secrets), SV-5 (Sentinel values)
- Depends on: WCR-050, WCR-051
- Locations:
  - main.gd:45-46 (`mapping`, `selected`), 258-271 (`menu_items`), 290-338 (`hover`, `choose`; `["shake","blur","flashes"][index - 2]` at 336), 340-357 (`options`, `back`), 375-377 (`_input` capture), 394-406, 1334
  - gameplay/controls.gd:22-23 (`page`, `rebinding := -1`), 87-96 (`rows`), 114, 123, 143
  - ui/hud.gd:185-216, 558-626, 688
  - gameplay/smoke.gd:158, 162-169, 184, 272, 284-287 (`choose(<literal index>)`, `menu_items().size() == 8`)
- Evidence: `choose()` decodes rows by position: `rows.size()-1` is Back, `-2` is Defaults, `-3` is Next page, and `index - 2` picks the settings key. `mapping` matters only in options mode, and `rebinding >= 0` only while mapping. Three call sites guard this separately. `capture()` indexes `bindings[rebinding]` with no guard of its own.
- Impact: Inserting or reordering one row (for example "Master volume") silently shifts every branch, so a row toggles a different setting from the one shown, and Back or Defaults hit the wrong action. A new exit from Settings (focus loss, controller disconnect) can leave `rebinding >= 0` and swallow all input. A path that calls `capture()` with -1 rebinds the last action.
- Fix direction: Build each menu row as `{label, action}` (an enum or Callable) plus its setting or action ID, and have `choose(i)` dispatch on `rows[i].action`. Replace `mapping` and `rebinding` with one `SettingsPage` enum (NONE, MAIN, BINDINGS, AWAITING_KEY) and reset it in `set_mode`. Have smoke choose rows by action ID.
- Acceptance check: Inserting a row in `menu_items()` needs no edit in `choose()`. `set_mode("paused")` during rebinding leaves no capture pending. Mouse, keyboard and pad each activate the displayed row.

### WCR-018: Boss plates, waves and stage counts are parallel tables and magic integers

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Illegal states
- Also reported by: SE-11 (Stringly-typed enums), SS-8 (Shared secrets)
- Depends on: WCR-059
- Locations:
  - main.gd:6-8, 20-24 (`MISSION_SIZE`, `BOSS_FLOORS`, `BOSS_CYCLES`, `EXPOSURE`), 761, 941-948 (`attack_time` and `attack_speed` are 3-element arrays indexed by stage), 972-980, 986, 1002-1015, 1034, 1050, 1066 (`BOSS_FLOORS.size() - 1`), 1080, 1320 (`"%d/3"`)
  - main.gd:425, 577, 582, 587, 1132, 1221 (`power == 1/2/3`); main.gd:748-761 (`number == 3`, `count = 1 if boss else 3`), 1204 (`wave == 2`)
  - ui/hud.gd:1203 (power chips in a different order); gameplay/smoke.gd:261 (`ruptures == 2`)
- Evidence: The stage index selects separate HP floors, attack cycles, exposure durations and attack tuning. The plate count of 3 appears in four separate places. Power and waves follow the same pattern (see WCR-021 and WCR-030).
- Impact: Adding a fourth HP floor sends the boss into a stage with no cycle or tuning (an index error at runtime), and the HUD still reads "/3". Moving one entry in one table gives a plate another plate's tuning. Retuning total HP leaves the absolute floors unchanged.
- Fix direction: Make one ordered `STAGES` table of complete records (HP boundary, exposure, attack cycle, per-attack tuning). Derive progression, the HUD plate total and the smoke expectations from it.
- Acceptance check: Changing the boss to four plates is a one-table edit with no index errors, and the HUD reads "n/4". Each current plate keeps its tuning.

### WCR-019: Off-screen or absent screen position is encoded as `Vector2(-1,-1)`

- Status: open
- Issue: #18
- Severity: medium
- Confidence: Confirmed
- Lens: Sentinel values
- Also reported by: SS-19 (Shared secrets)
- Depends on: WCR-062
- Locations:
  - main.gd:1256-1259 (`screen_point` returns `Vector2(-1,-1)` behind the camera), 1281 (`lead` is `Vector2(-1,-1)` when there is no target), 1333
  - ui/hud.gd:152-156 (`_v2` default `Vector2(-1,-1)`), 848-852 (`r.x < 0.0 or r.y < 0.0`), 894-896 (`vm.x < 0.0`), 904-905 (`ld.x >= 0.0 and ld.y >= 0.0`)
- Evidence: Three HUD readers use three different sign checks to mean "missing".
- Impact: `unproject_position` returns negative coordinates for real points just off the left or top edge. The HUD cannot tell these from "absent", so it drops the lead marker and snaps the reticle to the center. A new caller would draw at (-1,-1).
- Fix direction: Return a nullable value, or carry a `visible`/`valid` flag next to the pixel coordinates. Drop the `Vector2(-1,-1)` default from `_v2`.
- Acceptance check: `grep -n "Vector2(-1" main.gd ui/hud.gd` returns nothing. An absent lead, a point behind the camera and a point just past the left or top edge are each handled differently.

### WCR-020: `next_wave` and `gate_timer` use -1.0 to mean "not scheduled"

- Status: open
- Issue: #20
- Severity: medium
- Confidence: Confirmed
- Lens: Sentinel values
- Also reported by: none
- Depends on: WCR-054, WCR-057
- Locations:
  - main.gd:86, 479, 658-662, 1205-1209 (`next_wave`)
  - main.gd:96, 492, 665-672, 714, 1288 (`gate_timer`, checked with `>= 0.0`)
  - gameplay/smoke.gd:210 (`game.gate_timer > 0.0`)
- Evidence: `var gate_timer := -1.0` and `if gate_timer >= 0.0 … if gate_timer <= 0.0: gate_timer = -1.0`. The HUD checks `>= 0.0` and smoke checks `> 0.0`.
- Impact: One float encodes armed, ticking and finished. Smoke and the game disagree about 0.0 and pass only because that exact value never shows up on a checked tick. "Gate opening" is also split across `gate_timer` and `leg >= BEACONS.size()` (WCR-016).
- Fix direction: Add a small timer helper with `active`, `start(t)`, `stop()` and `tick(dt) -> bool`, or an explicit survey sub-state. Have the HUD and smoke use the same `is_active()` query.
- Acceptance check: No raw comparison of `gate_timer` or `next_wave` against 0 or -1 remains outside the helper. The smoke test passes.

### WCR-021: Power presets depend on ordinals and display abbreviations

- Status: open
- Issue: #2
- Severity: medium
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: SS-16 (Shared secrets)
- Depends on: WCR-052
- Locations:
  - main.gd:24, 55, 423-425, 480, 577-587, 1132, 1221, 1331
  - ui/hud.gd:272-277, 1194-1216, 1235-1248
  - gameplay/smoke.gd:178-180, 339-341, 349, 372
- Evidence: Ordinals 0-3 select balanced, engines, shields and weapons. A separate array holds the announcements, and another holds the strings `BAL`, `ENG`, `SHD` and `WPN`. The HUD parses those strings against its own differently ordered chip list. Smoke requests raw ordinals.
- Impact: Reordering the abbreviation array shows one preset while applying another's tuning. Renaming an abbreviation leaves every HUD chip inactive and the triangle centered.
- Fix direction: Add a `PowerPreset` enum with an explicit cycle order. Keep announcements and abbreviations as display data keyed by preset. Pass the enum value to the HUD and smoke.
- Acceptance check: Cycle all four presets. The announcement, HUD chip, triangle position, gameplay modifier and smoke choice agree. Reordering the cycle still keeps them in agreement.

### WCR-022: Flight action names are repeated strings across controls, main and smoke

- Status: fixed (PR #37)
- Issue: #14
- Severity: medium
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: WCR-050, WCR-051
- Locations:
  - gameplay/controls.gd:5-16, 35-40, 65-77, 82-84
  - main.gd:409-434 (`action_pressed` dispatches five actions by string), 558, 563-578
  - gameplay/smoke.gd:7, 177-181, 195-201, 217-219, 254-257, 293-299, 305-315, 327, 335-347, 356-360, 377-381, 406
- Evidence: The names `ahead`, `back`, `left`, `right`, `up`, `down`, `roll_l`, `roll_r`, `aim_l`, `aim_r`, `aim_u`, `aim_d`, `fire`, `boost`, `dodge`, `drift`, `view`, `power` and `target` are repeated as bare strings. They are also the section names in the saved config.
- Impact: If the spelling at registration and at dispatch drift apart, live input stops working while the smoke pilot still passes, because it calls the handler directly. Renaming an action orphans saved remaps.
- Fix direction: Declare the action IDs once as shared `StringName` constants, used by controls, main and smoke. Keep the existing config section names.
- Acceptance check: Existing saved bindings load. Remapped held and discrete actions work through real input events and through the pilot. `grep` finds the action literals only in the constant declarations.

### WCR-023: Ship kind tags are repeated strings, and an invalid kind builds an empty node

- Status: fixed (PR #35)
- Issue: #15
- Severity: medium
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: SO-7 (Speculative optionality)
- Depends on: WCR-066
- Locations:
  - main.gd:142, 149, 238-241, 508, 529-534, 755
  - art/models.gd:25-70 (the default branch returns an empty `Node3D`; animation returns silently when `vesper_art` or `kind` is missing)
  - art/ships/player_ship.gd:298, art/ships/enemy_ship.gd:213, art/ships/boss_ship.gd:241, art/ships/cockpit.gd:170
- Evidence: `player`, `enemy`, `boss` and `cockpit` appear in caller selection, builder dispatch, binder output and animation dispatch.
- Impact: A typo at construction logs an error and returns an invisible ship that still enters gameplay. A typo in a binder's `kind` tag builds the ship but silently skips its animation.
- Fix direction: Use a `ShipKind` enum or named factory functions, and reject unknown kinds at construction. Carry builder, binder and animator together in one record, or dispatch through the typed art object from WCR-012.
- Acceptance check: All four kinds build and animate through the game's entry points. An invalid kind fails at the factory, before anything is added to the scene.

### WCR-024: Fighter AI treats any non-`idle` state as aiming; the HUD requires `aim`

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: WCR-058
- Locations:
  - main.gd:764 (`"state":"idle"`), 909-927 (AI checks `!= "idle"`), 1310-1313 (HUD checks `== "aim"`)
- Evidence: The AI and the HUD test the same field against different literals.
- Impact: A typo in the `aim` assignment still draws the tracking line and fires the burst, but suppresses the "Hostile aiming" and "Shot line locked" warnings that tell the player to evade.
- Fix direction: Use a `FighterState` enum or one `aiming: bool`, read the same way by the AI and the HUD.
- Acceptance check: The warning and the line appear and disappear together during an aim cycle. A malformed state cannot trigger aiming without the warning.

### WCR-025: Boss attack properties are spread across keyed lookups by attack name

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: SS-9 (Shared secrets)
- Depends on: WCR-059
- Locations:
  - main.gd:22 (`BOSS_CYCLES`), 765 (`"attack":""`), 941-948 (`attack_time`, `attack_speed`), 972-987, 1001-1029 (firing branches), 1327-1328 (warning text)
- Evidence: Each of `lance`, `curtain` and `fan` has to resolve separately to a charge time, speed, label, firing branch and recovery time.
- Impact: A misspelled cycle entry fails the timing lookup while the boss moves into telegraph. A new attack added to the tuning maps without a firing branch plays its cue and recovers without firing anything.
- Fix direction: Give each attack one record (timing, speed, warning, recovery, firing handler) and have cycles reference the records. Validate that every definition is complete at startup.
- Acceptance check: Every attack in every plate's cycle shows its warning, fires its pattern and recovers. An incomplete definition is rejected before a mission starts.

### WCR-026: Sound cue and phase typos are dropped silently

- Status: fixed (PR #39)
- Issue: #16
- Severity: medium
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: SO-18 (Speculative optionality)
- Depends on: WCR-064
- Locations:
  - main.gd:247-249 (`cue`), and callers at 298, 439, 514, 579, 656, 703, 714, 751, 939, 963, 1025, 1037, 1058, 1074, 1083, 1098, 1102, 1143, 1186, 1190, 1220, 1231; main.gd:283-288
  - sound/score.gd:26-37, 72-74, 113-117 (unknown phase warns and returns), 135-164 (unknown cue returns silently), 249-254 (fade clamp)
  - tests/audio/fixture/main.gd:61-71, 88-90, 102-130
- Evidence: The cue names `shot`, `enemy_shot`, `hit`, `kill`, `boost`, `evolve`, `damage`, `boss`, `launch` and `ui` are repeated as literals. The literal `ui` also selects the non-spatial player.
- Impact: A typo at a gameplay call site silently drops that sound and its ducking, while the fixture still passes using its own correct spelling.
- Fix direction: Share a typed cue ID across the score, game and fixture. Keep filenames and spatial routing in each cue's definition. Report unknown cues and phases with their names.
- Acceptance check: All ten cues fire through gameplay with correct UI and spatial routing. A malformed cue produces a diagnostic.

### WCR-027: Smoke stages accept unchecked transition names

- Status: fixed (PR #26)
- Issue: #12
- Severity: medium
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: none
- Locations:
  - gameplay/smoke.gd:10, 14, 75-79 (`go`), 118, 135-140, 155-174, 185-288, 408-410
- Evidence: The stages (`menu`, `settings`, `controls`, `launch`, `leg1`, `astray`, `leg2`, `gate`, `fight`, `boss`, `replay`, `idle`, `retry`, `done`) are strings. The `match` has no default, and the timeout overrides are keyed by separately spelled strings.
- Impact: A mistyped transition matches no handler and silently waits for the generic timeout. A typo in a timeout key changes a real stage's time budget.
- Fix direction: Make a `Stage` enum with timeout overrides keyed by it, and route every transition through `go()`.
- Acceptance check: The pilot reaches victory and retry. An invalid stage fails immediately, and each timeout override applies to its own stage.

### WCR-028: Menu and rebind prompts repeat the input definitions

- Status: fixed (PR #25)
- Issue: #10
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-050
- Locations:
  - main.gd:374-378, 390-407 (built-in `ui_*` actions plus explicit Escape and Start checks)
  - gameplay/controls.gd:109-125 (the rebind handler repeats the cancel buttons)
  - ui/hud.gd:548-553, 688-695, 701-705, 1380 (hard-coded prompt keycaps)
- Evidence: Menu input handling, rebind cancellation and the prompt text each spell out the keys and pad buttons on their own.
- Impact: Changing the menu-back mapping leaves the help text or the rebind cancel path on the old input.
- Fix direction: Define menu actions and capture-cancel in one mapping, and build the prompt labels from it.
- Acceptance check: Change the menu-back input. The displayed hint, menu behavior and rebind cancel all follow it.

### WCR-029: The Veil Gate identity is tied to the third beacon

- Status: open
- Issue: #20
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-054
- Locations:
  - main.gd:9-14 (`BEACONS`), 219-226, 664-675, 695-714
  - gameplay/smoke.gd:208-213, 317-324
- Evidence: Survey completion follows `BEACONS.size()`, but the gate tint, burst position and the smoke pilot's navigation assume index 2, or completion after three legs.
- Impact: Inserting a survey leg before the gate tints the wrong beacon, plays the rupture at the wrong place and leaves the smoke pilot short of the gate.
- Fix direction: Mark the gate in the beacon data (`is_gate: true`), and have mission logic and smoke read the same route.
- Acceptance check: Insert a beacon before the gate. The beacon before it keeps the survey tint, and the rupture and the smoke pilot both reach the gate.

### WCR-030: Swarm total, wave schedule and formation encode the encounter separately

- Status: open
- Issue: #20
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none (IS-9, in WCR-018, also mentions `MISSION_SIZE` and `wave == 2`)
- Depends on: WCR-057
- Locations:
  - main.gd:7 (`MISSION_SIZE = 6`), 658-662, 675, 746-765, 914, 926, 933, 1197, 1203-1210, 1332
  - gameplay/smoke.gd:215-216, 229-230; ui/hud.gd:735, 767, 1120-1127
- Evidence: The six-kill total assumes two waves of three. Wave numbers pick the fighter variants and the boss transition. The formation's Y-offset array has three slots, no matter how many fighters spawn.
- Impact: A fourth fighter in a wave indexes past the formation array. Changing wave sizes leaves the HUD total and the boss transition stale.
- Fix direction: Make an encounter table of wave entries (spawn records, behaviors, transition), and derive the HUD total and smoke expectations from it.
- Acceptance check: Add a fourth fighter to a wave. Placement, the HUD total, the boss transition and the smoke check are all correct.

### WCR-031: Fighter aim-freeze cutoff 0.34 is written three times

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-058
- Locations:
  - main.gd:918 (`if foe.aim_t > 0.34`), 921 (line color, `foe.aim_t <= 0.34`), 1313 (warning, `foe.aim_t <= 0.34`)
- Evidence: Tracking, line color and the "Shot line locked" warning each compare against their own `0.34` literal.
- Impact: Retuning one site lets the red line and the warning claim a lock while the aim point still moves, which misleads the player about when to evade.
- Fix direction: Use a named constant, or compute an `aim_locked` state once per fighter and feed it to the line and the HUD.
- Acceptance check: Change the cutoff in one place. The aim point, line color and warning switch on the same tick.

### WCR-032: Boss aim-freeze cutoff 0.4 is written three times

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-059
- Locations:
  - main.gd:985 (`if foe.mode_t > 0.4`), 987 (line color, `foe.mode_t <= 0.4`), 1327-1328 ("FIRING" warning)
- Evidence: The boss's tracking update, line color and warning each use their own `0.4`.
- Impact: Retuning one site makes the warning or line disagree with when the boss actually stops tracking.
- Fix direction: Use a named constant, or compute `aim_locked` once and send it with the telegraph.
- Acceptance check: Retune the cutoff once. The line, warning and tracking all change on the same tick.

### WCR-033: Fighter lead prediction repeats the bolt speed

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-058, WCR-055
- Locations:
  - main.gd:817-819 (`lead_point(…, 112.0)`), 918-921, 929-938 (both firing branches repeat `112.0`)
- Evidence: The lead calculation and both fire calls each carry their own `112.0`.
- Impact: Retuning bolt speed at the fire call leaves the predictor aiming for a different flight time, so fighters miss consistently, or hit when they should not.
- Fix direction: Read the speed from one fighter projectile constant or definition.
- Acceptance check: Change the speed once. The predictor and both bolt patterns use the new value.

### WCR-034: Boss lance follow-up shots repeat the opening shot's tuning

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-059
- Locations:
  - main.gd:944-945, 957-963 (follow-ups hard-code `150.0` and the `0.24` interval), 999-1009 (the first shot uses the `attack_speed` lookup)
- Evidence: The first lance bolt gets its speed from the table, and the follow-ups use literals. Damage, scale and cadence are written at both sites.
- Impact: A lance tuning change affects only some of the shots in a salvo.
- Fix direction: Use one lance shot profile and one burst scheduler for every shot in the salvo.
- Acceptance check: Change lance speed, damage, scale and cadence once. All three bolts follow the change.

### WCR-035: Curtain centering uses a lane center separate from the lane count

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-059
- Locations:
  - main.gd:1014-1020
- Evidence: Gap selection and the loop use nine lanes, while the position math subtracts a separate center index of 4.
- Impact: Widening the curtain skews the pattern, and the gap can never reach the new lanes.
- Fix direction: Derive the center and the gap range from one lane-count constant.
- Acceptance check: Set the count to 11. The curtain stays centered and the gap can reach both ends.

### WCR-036: Evade duration and cost each have two sources

- Status: open
- Issue: #2
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none (SV-4, in WCR-077, also notes the duplicated 0.42)
- Depends on: WCR-052
- Locations:
  - main.gd:432-438 (eligibility and payment each use `0.24`; `dodge = 0.42`), 546-547, 600-602 (`sin(PI * dodge / 0.42)`), 1212-1216
  - gameplay/smoke.gd:405-406 (the pilot's own energy threshold)
- Evidence: The movement envelope divides by a second copy of the 0.42 duration, and the energy cost appears twice.
- Impact: Retuning the duration distorts the movement pulse relative to the invulnerability window. Updating one cost site allows dodges the player cannot afford, or blocks ones they can.
- Fix direction: Make named `DODGE_TIME` and `DODGE_COST` constants and a `can_dodge()` check that smoke also uses.
- Acceptance check: Retune both values. The movement pulse matches the invulnerability window, and eligibility matches payment at the energy boundary.

### WCR-037: Target and waypoint projection repeat the edge policy in main and HUD

- Status: open
- Issue: #18
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-062
- Locations:
  - main.gd:1262-1276, 1299-1307 (behind-camera projection and ray-to-rectangle math, written twice)
  - ui/hud.gd:933-941, 979-1011, 1019-1034, 1386-1388 (a second clamp with different margins and bottom inset)
- Evidence: main.gd projects and clamps each marker, then the HUD clamps it again with different bounds.
- Impact: A resolution or margin change makes markers flip to the edge at different times, or get moved twice.
- Fix direction: Use one projection routine and one HUD-aware edge rectangle for both classifying and placing markers.
- Acceptance check: Move a target and a waypoint past all four edges and behind the camera, at several aspect ratios. Transitions are consistent and edge markers stay fully visible.

### WCR-038: Beacon core visibility depends on child order

- Status: open
- Issue: #20
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-054
- Locations:
  - main.gd:192-204 (build adds the ring, then the core), main.gd:720 (`beacon_ring.get_child(1).visible = leg < BEACONS.size()`)
- Evidence: The core is found by child index 1.
- Impact: Adding a decorative child before the core hides the wrong node, and the solid core stays visible while the gate expands through the camera.
- Fix direction: Keep a typed reference to the core from construction.
- Acceptance check: Insert a decorative child, and only the core disappears during the rupture.

### WCR-039: Carrier collision proxies duplicate render geometry

- Status: open
- Issue: #21
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-053
- Locations:
  - main.gd:25, 109-114, 609-627 (deck collision repeats the runway extents)
  - art/world.gd:41-55, 74-82 (hand-placed proxies for hangars, sponson and islands)
  - art/cosmos/carrier.gd:53-56, 99-124 (render geometry)
- Evidence: Collision positions and extents are authored separately from the carrier mesh.
- Impact: Moving an island or changing the deck length in the art leaves a collider at the old geometry, so the player hits something invisible or flies through something solid.
- Fix direction: Generate the collision proxies from the carrier's part positions and extents, with explicit per-part padding.
- Acceptance check: Move an island and shorten the deck. Collision follows both changes, and the launch corridor stays clear.

### WCR-040: Evolved attachments are enumerated separately by builder and binder, and missing pivots are skipped

- Status: fixed (PR #35)
- Issue: #15
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: SO-8 (Speculative optionality)
- Depends on: WCR-066
- Locations:
  - art/ships/player_ship.gd:186-193, 264-278 (builds `Evo0`…`Evo6`), 291-308 (`bind()` searches seven names and drops any that are missing), 357-368, 365
  - art/ships/cockpit.gd:118-132 (iterates a spec array), 161-171 (`bind()` fetches four fixed names), 190-199; both animators assume a child named `"Mesh"`
- Evidence: The builders and binders keep separate counts and names for the same attachments.
- Impact: An added frond stays hidden. A renamed pivot silently disappears from the evolved silhouette. Removing a cockpit frond causes a missing-node lookup.
- Fix direction: Bind from the same attachment definitions the builder used, or tag attachments and discover them. Fail loudly when a required pivot is missing.
- Acceptance check: Add and remove one attachment on each model. All present fronds animate. Renaming a pivot produces a bind error.

### WCR-041: Cockpit screen roles are positional IDs shared with a shader fallback

- Status: fixed (PR #35)
- Issue: #15
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: SE-21 (Stringly-typed enums)
- Depends on: WCR-066
- Locations:
  - art/ships/cockpit.gd:11-16 (`SCREENS` rows with an ID column), 101-108 (build sets `screen_id` from `spec[2]`), 161-166 (bind regenerates IDs from the loop index)
  - art/ships/materials.gd:337, 352-378 (the shader picks content by ID thresholds, and everything else falls to the third layout)
- Evidence: The build step and the bind step assign IDs differently, and the shader decodes them with numeric ranges.
- Impact: A non-consecutive ID breaks the bind lookup, and an unknown ID silently renders the third layout.
- Fix direction: Name the screen roles, bind using the authored spec, keep the ID through duplication, and map roles to shader content in one place.
- Acceptance check: Reorder the screen specs and move one instrument. Every screen keeps its intended content.

### WCR-042: Mesh placement and shading repeat geometry algorithms

- Status: fixed (PR #38)
- Issue: #17
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-065
- Locations:
  - art/ships/enemy_ship.gd:30-39, 47-62, 73-90; art/ships/boss_ship.gd:28-37
  - art/ships/mesh_kit.gd:152-175, 198-218
  - art/ships/player_ship.gd:139-148, 168-189; art/ships/cockpit.gd:125-128, 145-158
- Evidence: Enemy armor samples its own superellipse formula, separate from the hull. Blade coloring recomputes the airfoil coordinates and chord curve. Profile interpolation and the evolved-frond generators are copied between models.
- Impact: Changing the hull cross-section detaches the armor. Changing airfoil sampling misplaces paint. A shared change lands in only one copy.
- Fix direction: Share the cross-section sampling, pass the generated blade coordinates to the color callback, and move the profile and frond algorithms into mesh_kit.gd with per-model parameters.
- Acceptance check: Change the cross-section and blade sampling. The armor stays in contact and the stripes stay aligned. Both frond models change together.

### WCR-043: Generated audio inventory and tempo are defined separately in generators and runtime

- Status: fixed (PR #39)
- Issue: #16
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-116, WCR-064
- Locations:
  - sound/tools/music.py:5-7, 19-23, 115-122, 315-318, 342-360; sound/tools/sfx.py:4, 146-153
  - sound/score.gd:9-12, 23, 26-37, 70-76, 189-195, 234-247
- Evidence: The generators and the runtime each write out the bank file names, variant counts and 128 BPM. The air stem hard-codes a 30 s modulation period.
- Impact: Renaming or adding generated audio leaves runtime paths stale and cues missing. A tempo change moves runtime beat cuts off the baked beat.
- Fix direction: Use one shared bank manifest (JSON) for the inventory and tempo, read by the generators and the score. Derive modulation periods from the buffer length.
- Acceptance check: Change the tempo and one variant in the manifest and rebuild. The exported score loads every stream and cuts on the new beat.

### WCR-044: Music progression splits chord and bass roots into parallel tables

- Status: fixed (PR #38)
- Issue: #17
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-116
- Locations:
  - sound/tools/music.py:9-11 (`CH`, `ROOT`, `BCH`, `BROOT`), 100-105, 141-144, 189-195, 204-209, 219-223, 239-253, 258-263, 276-281
- Evidence: Chord notes and roots are separate positional tables.
- Impact: Editing or reordering a chord leaves the bass or the boss drone on the old root.
- Fix direction: Make each progression step one record (`notes`, `root`, `bars`).
- Acceptance check: Change the second chord in each progression, and the bass or drone follows it.

### WCR-045: Sky bake and shader independently encode the projection and sun

- Status: fixed (PR #38)
- Issue: #17
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-115
- Locations:
  - art/cosmos/source/vault.cpp:46, 58-63, 105, 166, 177, 189-202
  - art/cosmos/source/bake.py:9, 14-16, 20-24, 41-45
  - art/cosmos/heavens.gdshader:3-13; art/world.gd:4-5, 13-15
- Evidence: The shader repeats the baked sun direction and the inverse equirectangular mapping. bake.py assumes the C++ output is 2:1 RGBA with the star mask in channel 3.
- Impact: Moving the sun in one place separates the HDR disc from its glare. A format change flips the sky or breaks the reshape.
- Fix direction: Define the sun direction and projection in one place (a shared header, or a sidecar file written by the baker), and give the baker output a validated header.
- Acceptance check: Move the sun and change the resolution. The disc and glare coincide, and the sky's orientation and star masking are correct.

### WCR-046: Export scripts and presets duplicate paths and version choices

- Status: open
- Issue: #21
- Severity: medium
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-067
- Locations:
  - scripts/godot:5-9; scripts/export-mac.sh:5-11, 23, 38; project.godot:8; export_presets.cfg:3, 12, 17-18
  - tests/audio/run.sh:5, 7-11; tests/audio/fixture/export_presets.cfg:3, 7-8, 13-14; tests/audio/fixture/project.godot:4, 6; tests/audio/fixture/main.gd:145-148
- Evidence: The editor path, the template path (`4.8.stable`), preset names, app locations and the report path are each written in several files.
- Impact: A Godot upgrade or a fixture rename leaves one export on old tools, or a runner looking for the old executable or report.
- Fix direction: Share the editor and template selection in one sourced shell file. Use one app path per export, and have run.sh read the report path that the fixture prints.
- Acceptance check: Change the fixture app name and the template directory. Export, launch and report collection all resolve the new locations.

### WCR-047: Required game scripts are wired as optional components

- Status: open
- Issue: #21
- Severity: medium
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:36-39, 109-114, 152-161, 232-249, 279-288, 369, 537-538
  - art/world.gd:71; ui/hud.gd:14
- Evidence: `component()` loads four fixed, tracked scripts (world, models, HUD, score) and returns null if a path is missing. Callers then probe `has_method` or `has_signal` and branch on whether the component exists. Without the model factory, the ship helper returns an empty `Node3D`.
- Impact: A broken path or a renamed member leaves the game running with no collisions, no menu input, invisible ships or no audio, and nothing reports it. Dynamic access also turns off static member checks.
- Fix direction: `preload` the four scripts as typed constants, construct them directly and connect signals directly. Keep only the smoke-pilot component optional.
- Acceptance check: The game launches and plays normally. A deliberately broken required path fails at load with the missing dependency named.

### WCR-048: The audio bank can report ready with required assets missing

- Status: fixed (PR #27)
- Issue: #7
- Severity: medium
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-009
- Locations:
  - sound/score.gd:66-76, 145-146, 190-224, 230-239, 257-264
  - tests/audio/fixture/main.gd:86-98, 131-135
- Evidence: A missing asset or a failed threaded load leaves `_streams` incomplete, yet `_build_music()` still creates players and sets `_music_ready = true`. Effects and stingers skip missing streams silently.
- Impact: A broken export announces readiness while dropping part of the score. If a stem is missing, the fixture dereferences a null stream in its loop check.
- Fix direction: Keep loading asynchronous, but validate the full required bank once all requests settle. Report each failed asset by name, and set readiness only on success. Have the fixture stop with a clear result when streams are missing.
- Acceptance check: A complete export passes. An export missing one stem reports that stem, never reports ready, and does not crash.

### WCR-049: The mission pilot depends on the rules it is meant to check

- Status: fixed (PR #26)
- Issue: #12
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - gameplay/smoke.gd:144, 157, 234, 273, 317, 343, 363, 385
- Evidence: The pilot reads beacon coordinates, enemy Dictionaries, boss modes and projectile velocities. It steers using the game's own `intercept()` result and asserts through internal modes, flags and counters.
- Impact: Refactoring how state is stored breaks the pilot even when gameplay is unchanged. A lead-math change moves the aim and the pilot's steering together, so only "did we win" checks the calculation.
- Fix direction: Keep the mission smoke test. Add focused fixtures (GUT, which is free, or a small headless test scene) driven by input and stable observations: projected lead, visible objectives, projectile paths, end screens.
- Acceptance check: Renaming a private boss field leaves the behavior checks passing. Reversing the lateral lead offset fails an aiming check.

### WCR-050: Native input routing and menu navigation bypass the smoke assertions

- Status: open
- Issue: #19
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:152, 163, 273, 290, 340, 345, 359, 374
  - ui/hud.gd:187, 204, 558, 1385
  - gameplay/smoke.gd:157, 293
- Evidence: The pilot calls `choose`, `back` and `action_pressed` directly and injects held actions by name. Smoke mode turns off autopause and captured-mouse handling. HUD clicks rely on hit rectangles that only exist after drawing.
- Impact: Keyboard and pad menu routing, mouse steering, clicking rows after scrolling, and pause on focus loss can all regress while the pilot still finishes the mission.
- Fix direction: Feed real `InputEvent`s through a deterministic scene fixture. Cover title and paused settings, navigation wrap, clicking and hovering rows, mouse capture during flight, and focus loss.
- Acceptance check: Keyboard, pad and mouse each activate the intended row. Settings opened from pause return to pause. Focus-out during flight pauses and releases the mouse.

### WCR-051: Binding capture, conflicts and persistence have no round-trip test

- Status: fixed (PR #37)
- Issue: #14
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - gameplay/controls.gd:5, 26, 64, 79, 87, 98, 109
  - main.gd:317, 374; gameplay/smoke.gd:163
- Evidence: The only binding assertion checks that the first controls page has eight rows. Capture normalizes events, swaps duplicates, reapplies the B boost fallback and saves. Startup reloads the saved bindings or falls back to the defaults.
- Impact: A wrong axis sign, a binding lost in a swap, a duplicated B action or a failure to persist all pass the pilot, because the pilot presses action names.
- Fix direction: Add InputMap and config tests that use an isolated user-data directory. Cover keys, mouse buttons, both axis directions, triggers, cancel with Esc or Start, ignored input, page wrap and Defaults.
- Acceptance check: Rebinding B removes the boost fallback. A duplicate swaps both actions. A 0.8 stick deflection is ignored, and a larger one keeps its sign. A fresh instance restores the saved bindings and labels.

### WCR-052: Flight and resource checks stop at control toggles

- Status: open
- Issue: #2
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:414, 540, 562, 1212; gameplay/smoke.gd:174, 339, 385
- Evidence: Smoke checks forward motion and that drift, power and dodge turn on. It never checks six-axis response, momentum in drift, boost thresholds, dodge cost or invulnerability, shield overflow into hull, or recharge after the hurt timer.
- Impact: A flight axis, inertial drift or power allocation can break while the mission still clears.
- Fix direction: Use fixed-step flight and damage fixtures with controlled action strengths and known starting resources.
- Acceptance check: Released input keeps momentum in drift and eases to cruise otherwise. Boost respects its start and sustain thresholds. A dodge during an incoming hit takes no damage. Shield damage spills into hull. Recharge waits for hurt to expire.

### WCR-053: Collision and obstacle contracts lack boundary tests

- Status: open
- Issue: #21
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:25, 109, 609, 636, 888; art/world.gd:71, 76, 109; art/cosmos/carrier.gd:53, 99
- Evidence: Deck pushout, sphere pushout for the carrier and rocks, enemy contact damage and the world boundary are all untested. Smoke checks launch movement only.
- Impact: A geometry or flight refactor can leave invisible obstacles, solid-looking pass-throughs, unstable bounces or a boundary that does nothing.
- Fix direction: Test a clear launch corridor and representative carrier, rock and enemy contacts, observing position, velocity and damage. Exercise the range limit heading both outward and inward.
- Acceptance check: The ship clears the launch centerline, exits each contact along the expected normal, takes contact damage only when it should, and can steer back inside the limit.

### WCR-054: Survey checks omit scan boundaries and fallback timing

- Status: open
- Issue: #20
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:219, 664, 695, 729, 786, 1287; gameplay/smoke.gd:198, 204, 209, 280
- Evidence: Smoke covers one flown survey and one unattended fallback. It does not check scan build-up and decay at the radius, the routes to off-course guidance, reminder throttling, the gate countdown, or that the squad actually leads toward the beacon.
- Impact: Scan progress or guidance can become misleading while both routes still reach combat.
- Fix direction: Use a fixed clock and positions just inside and outside the scan radius. Observe progress, wing direction, guidance messages and the first contacts.
- Acceptance check: A brief exit decays partial scan. Each completion advances exactly one leg. The wing points toward the active beacon when guiding. The gate spawns one first wave after its countdown.

### WCR-055: Target ranking and predictive aim have no independent oracle

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:427, 554, 568, 813, 817, 1109, 1123, 1131, 1281; gameplay/smoke.gd:217, 343, 363
- Evidence: Smoke toggles the lock and steers by `intercept()`. Nothing independently checks the ranking by angle and distance, exclusion of dying targets, rear-target selection under lock, target replacement, lead caps or the snap cone.
- Impact: A refactor can favor the wrong enemy, show a lead that differs from where the shot goes, or widen the snap cone, with no check failing.
- Fix direction: Seed stationary, crossing, retreating, rear and dying targets. Compute the expected lead independently, and observe selection, the reticle and the launch direction.
- Acceptance check: Front-only and all-angle search pick the expected targets. A killed target is replaced. Crossing lead matches a known intercept. Far lead respects its cap. Shots just outside the cone keep the manual direction.

### WCR-056: Projectile sweep, expiry and removal order are untested

- Status: open
- Issue: #21
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:842, 1063, 1145, 1150
- Evidence: Hits use a segment-to-target distance test. Hostile bolts expire before the contact check and friendly bolts after it. A boss rupture expires hostile bolts during the same reverse loop.
- Impact: Replacing the sweep with an endpoint check lets fast bolts tunnel through targets. Moving removal into rupture handling can skip a bolt or invalidate an index.
- Fix direction: Build a small combat scene with controlled bolt positions, speeds, lifetimes and target radii, including a plate break while several hostile bolts are live.
- Acceptance check: A fast bolt hits when it crosses a target, and a near miss passes. After a plate rupture, no hostile bolt can deal damage.

### WCR-057: Wave pacing and symbiosis are checked only at boss entry

- Status: open
- Issue: #20
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:643, 746, 786, 1131, 1179; gameplay/smoke.gd:216, 230
- Evidence: Smoke checks the first wave and the final kill count with `evolved` set. It does not check shard creation, absorption by distance versus timeout, repairs, the evolved fire pattern, the delays between waves or squad fire.
- Impact: The mission stays winnable even if progression timing, repairs or the evolved weapon break.
- Fix direction: Drive individual kills in a fixed-step scene, and observe the shard, vitals, projectile spread and cadence, squad shots and spawn order.
- Acceptance check: The first kill creates exactly one shard. Either absorption path applies the repair and twin fire once. Each cleared wave triggers its own delay and repair.

### WCR-058: Fighter attacks and evasion lack behavior-level tests

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:821, 849, 900, 929, 1309; gameplay/smoke.gd:222, 262
- Evidence: Fighters break off when aimed at, track and then freeze an aim point, and use single, double or fan attacks depending on the wave. Smoke only counts telegraphs.
- Impact: Fighters can stop evading, keep tracking after the visible freeze, or all share one attack, and smoke still passes.
- Fix direction: Use seeded fighter fixtures that capture the warning, the frozen aim point and the resulting bolt path, for each wave-two role.
- Acceptance check: A course change after the freeze leaves the aim point unchanged. The shot follows the frozen point. Roles keep distinct patterns. The evasion cooldown prevents repeated breaks.

### WCR-059: Boss tests count milestones but not individual attack and armor rules

- Status: fixed (PR #36)
- Issue: #13
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:941, 950, 999, 1031, 1040, 1047, 1086, 1212, 1314; gameplay/smoke.gd:242, 260
- Evidence: Smoke checks an early HP bound, the total exposures, two ruptures and the warning count. It does not check each plate's damage floor, a failed exposure resealing, attack order and geometry, or immunity during the collapse.
- Impact: Stage tuning or attack wiring can regress while the totals and victory still pass. The pilot can also adapt to changed attack timing and hide it.
- Fix direction: Write one fixture per attack. Drive the boss through an expired exposure, an exact-floor hit, an overkill hit and the final collapse.
- Acceptance check: Lance, curtain and fan match their stage rules. Sealed damage cannot break a plate. An expired exposure reseals. Only the final collapse produces victory.

### WCR-060: Retry and replay are checked before stale state can show

- Status: fixed (PR #31)
- Issue: #9
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:71, 294, 441, 498, 503, 1139; gameplay/effects.gd:82; gameplay/smoke.gd:271, 283
- Evidence: Replay and retry assert a few fields right after the reset. There is no restart from the middle of combat and no comparison of the first frames after a reset. Ship-art state is never checked; WCR-005 is a bug this gap let through.
- Impact: Deferred nodes, stale visuals or timers, and behavior that depends on history show up after the immediate checks pass.
- Fix direction: Launch, dirty each subsystem, then restart, retry, replay and return to title through the menu. Step past deferred frees and compare against a fresh launch.
- Acceptance check: No old foe, bolt, effect or shard survives a reset. The next launch has the expected beacon, camera, vitals, ship art, input state and first weapon behavior.

### WCR-061: Unknown or alternate smoke pilot profiles pass on either outcome

- Status: fixed (PR #26)
- Issue: #12
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: SE-16 (Stringly-typed enums)
- Depends on: none
- Locations:
  - gameplay/smoke.gd:33-46 (profile parsing accepts any text), 149-154, 343-348, 364-366, 385, 396, 405-408
- Evidence: Any profile other than `expert` finishes on either victory or defeat, before the expert assertions run. `novice` has no branch of its own; it is whatever falls through. `--pilot=experrt` silently runs the novice policy and prints SMOKE PASS.
- Impact: Automated callers can read SMOKE PASS as full mission coverage when the profile was mistyped, or when the expected outcome changed.
- Fix direction: Parse the profile into an enum and exit with the accepted values on failure. Give the balance probes explicit expected outcomes, or report them separately from the regression verdict.
- Acceptance check: An unknown profile exits nonzero before launch. A profile with a declared outcome fails when the opposite result is forced.

### WCR-062: HUD projection and layout have no geometric or visual assertions

- Status: open
- Issue: #18
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:1256, 1261; ui/hud.gd:159, 228, 245, 422, 426, 809, 874, 917, 974, 1251, 1274, 1322; gameplay/smoke.gd:126
- Evidence: The pilot checks one objective string, and the optional captures only prove that PNG files were saved.
- Impact: A projection, data or layout refactor can hide a target or a warning during combat and still produce valid captures.
- Fix direction: Feed fixed HUD states at several viewport sizes. Assert projected positions and number formatting directly, and keep a small set of rendered reference images.
- Acceptance check: A target directly behind the camera gives a finite edge marker. An invalid lead is hidden. Distance and time labels switch units correctly. Flight, pause and boss views keep readable markers.

### WCR-063: Camera and accessibility settings lack observable tests

- Status: open
- Issue: #21
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - main.gd:116, 329, 419, 548, 1237; gameplay/controls.gd:20, 79; gameplay/effects.gd:53; ui/hud.gd:744, 809, 1251, 1322; gameplay/smoke.gd:192
- Evidence: Smoke checks cockpit and exterior visibility. It never toggles shake, blur or flashes, and never compares camera transform or FOV. WCR-008 is a bug this gap let through.
- Impact: A toggle can be saved and displayed while the code that should use it ignores it.
- Fix direction: Change the settings through the public Settings path, reload them, and compare controlled boost, damage, explosion and camera-switch scenes.
- Acceptance check: Each camera settles at its expected transform and FOV. Shake off removes camera offsets. Blur off removes the overlay, the FOV kick and the speedlines. Flashes off suppresses rings and pulses.

### WCR-064: Audio diagnostics depend on score internals and skip live mixing rules

- Status: fixed (PR #39)
- Issue: #16
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: WCR-009
- Locations:
  - main.gd:247, 283, 366; sound/score.gd:66, 96, 113, 135, 167, 190, 211, 230, 249, 266, 277
  - tests/audio/fixture/main.gd:76, 102, 128
- Evidence: The fixture reads `_music_ready` and `_streams`, and pokes `_players` volume, bus and position. Its phase captures average several seconds of output. It never checks beat alignment, interrupted transitions, duck recovery, voice reuse, spatial routing or shutdown.
- Impact: A pool or loader refactor breaks the fixture even when output is identical. Wrong phase timing or voice stealing passes a healthy-looking aggregate.
- Fix direction: Exercise `set_phase`, `play_fx` and `shutdown` with short known streams and observable output, through the public API.
- Acceptance check: A queued phase lands on the next beat, and an immediate exit phase cancels it. A cue ducks the music and then restores it. Left and right sources pan correctly. Shutdown stops all audio.

### WCR-065: Shared mesh generation has no topology tests

- Status: fixed (PR #38)
- Issue: #17
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - art/ships/mesh_kit.gd:21, 28, 44, 55, 81, 152, 167, 179, 198, 222, 245, 268, 281, 291; art/world.gd:84; art/cosmos/carrier.gd:19, 137
- Evidence: The builders produce indexed surfaces with explicit winding, normals, UVs and seams. Nothing checks them.
- Impact: A refactor of a shared helper can damage every ship silhouette without changing any gameplay result.
- Fix direction: Test small analytic inputs (grid, ring, tube, disc) and representative built meshes for valid indices, winding, finite normals and seam behavior.
- Acceptance check: Known shapes keep their expected topology and orientation. Ship, carrier and rock meshes have valid, non-empty surfaces.

### WCR-066: Ship animation and per-instance material contracts are untested

- Status: fixed (PR #35)
- Issue: #15
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - art/models.gd:25, 58, 73; art/ships/player_ship.gd:197, 291, 312; art/ships/cockpit.gd:62, 161, 174; art/ships/enemy_ship.gd:151, 209, 216; art/ships/boss_ship.gd:170, 235, 252; art/ships/materials.gd:398; main.gd:238, 523
- Evidence: Ships duplicate templates, bind named children, and animate through per-instance shader parameters. Smoke checks only visibility and the `evolved` flag.
- Impact: A renamed uniform, a wrong binding or a shared-material mutation leaves ships motionless, or applies one ship's state to all of them.
- Fix direction: Build each kind, animate two instances at fixed times with different throttle and evolution values, and check the transforms and shader parameters.
- Acceptance check: The player and cockpit show their evolution. Enemy and boss motion is visible. Animating one instance leaves a second one untouched.

### WCR-067: Native export safety paths lack a regression fixture

- Status: open
- Issue: #21
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - scripts/godot:4; scripts/export-mac.sh:4, 15, 23, 35, 39; export_presets.cfg:7; tests/audio/run.sh:4; tests/audio/fixture/export_presets.cfg:1
- Evidence: The export script imports, stages, checks the signature, replaces the app and restores it via a trap. Nothing exercises the failure paths.
- Impact: A change to staging or trap ordering can delete or strand the last good app on a failed build.
- Fix direction: Run the script in a temporary workspace with stubbed editor, signing and move failures.
- Acceptance check: A failed import or signing leaves the old app in place. A failed replace restores it. Interrupted runs release their lock.

### WCR-068: Focused regression tests have no documented run command

- Status: fixed (PR #26)
- Issue: #12
- Severity: medium
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - README.md:85, 112; docs/HANDOFF.md:65; sound/README.md:4; tests/audio/run.sh:1
- Evidence: The README documents the mission smoke test and the benchmark only. There is no CI, no focused Godot or Python test runner, and no README entry for `tests/audio/run.sh`.
- Impact: A refactor of core rules relies on the aggregate smoke run alone. No single command runs the narrower checks and propagates their failures.
- Fix direction: Document free, headless commands: a GUT suite, `python3 -m unittest` for the tools, and the native audio fixture, with prerequisites and exit behavior.
- Acceptance check: From a fresh checkout, following the documented commands runs every suite, and a deliberate failure returns nonzero.

### WCR-069: HUD-internal positional tuples and string-keyed fade and meter state

- Status: open
- Issue: #18
- Severity: low
- Confidence: Likely
- Lens: Implicit types
- Also reported by: SE-19 (Stringly-typed enums), SE-20 (Stringly-typed enums)
- Depends on: WCR-062
- Locations:
  - ui/hud.gd:68-69 (`_a`, `_gt` fade dicts keyed `title`, `opts`, `pause`, `end`, `hud`, `boss`), 74-75 (`_sv`, `_gh` meters keyed `hull`, `shield`, `energy`, `boss_hp`), 117-126 (`_glyphs`), 197-200, 228-266, 267-270, 512-520 (`corners`), 644, 676, 700-716 (`entries`), 721, 746, 767-774, 817-821, 1172-1193 (`rows := [["HULL","hull"], …]`), 1252, 1266-1271, 1350-1372 (`pages`), 1390-1399; main.gd:1330
- Evidence: `var key: String = rows[i][1]; var v: float = _sv[key]`. `_process` iterates one fade dict and indexes the other directly. The meter keys must match the `hud_data()` keys.
- Impact: Adding a fade group to only one dict causes a missing-key lookup every frame. Swapping a `[label, key]` pair draws the wrong text with no error. The meter-key link to main.gd crosses files.
- Fix direction: Give each fade group one typed record (enum ID, alpha, age), and give each meter a descriptor (accessor, smoothing, colors, thresholds). Use small inner classes for `HintItem`, `Corner` and `Glyph`.
- Acceptance check: `grep -nE 'rows\[i\]\[[01]\]|_a\["' ui/hud.gd` returns nothing. Every panel transition and meter range draws as before.

### WCR-070: Procedural-art keyframe tables are indexed by magic column numbers

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Likely
- Lens: Implicit types
- Also reported by: none
- Depends on: WCR-065
- Locations:
  - art/ships/enemy_ship.gd:15-37, 157; art/ships/boss_ship.gd:16-35 (`KEYS` rows read as `a[f]`; `_key` is copied in both files)
  - art/ships/cockpit.gd:11, 95-108 (`spec[0..2]`), 119-129 (`e[0]`, `e[1]`)
- Evidence: `_key(t, f)` returns `lerpf(float(a[f]), float(b[f]), u)`, where `f` is a column number passed in by callers.
- Impact: A column in the wrong order gives a wrong mesh shape. A fix to one copy of `_key` does not reach the other.
- Fix direction: Name the columns (`const T := 0`, `const RADIUS := 1`) or use a `Keyframe` class, and move `_key` into mesh_kit.gd.
- Acceptance check: `_key` is defined once, no literal `spec[n]` or `KEYS[k][n]` indexes remain, and the geometry renders the same.

### WCR-071: HUD derives evolved, drift and camera edges from boolean snapshots

- Status: fixed (PR #24)
- Issue: #11
- Severity: low
- Confidence: Confirmed
- Lens: Implicit events
- Also reported by: none
- Depends on: WCR-062
- Locations:
  - ui/hud.gd:76, 84-89 (`_seeded`, `_evo_prev`, `_drift_prev`, `_cam_prev`), 166-177, 197-201
  - main.gd:417 (drift toggle), 420 (camera toggle), 652 (`evolved = true`), 460-463 (reset)
- Evidence: `if _seeded and evo and not _evo_prev: _evo_t = 0.0`, and the same shape for drift and camera.
- Impact: A toggle and toggle-back inside one frame plays no pulse. A restart with drift on reads as a toggle, so the FLIGHT readout pulses. Any new consumer has to copy the `_prev` pattern.
- Fix direction: Emit `drift_toggled`, `view_toggled` and `evolved` signals from the lines that change them, or call HUD pulse methods. Drop the `_prev` fields and `_seeded`.
- Acceptance check: No pulse plays on restart. `grep -n '_prev' ui/hud.gd` returns nothing.

### WCR-072: Smoke test rebuilds "core exposed" edges by polling flags

- Status: fixed (PR #26)
- Issue: #12
- Severity: low
- Confidence: Likely
- Lens: Implicit events
- Also reported by: none
- Depends on: none
- Locations:
  - gameplay/smoke.gd:249-257, 372; main.gd:1032-1033, 1041, 1062
- Evidence: `if boss.exposed and not flags.has("exposed")` and two sibling branches, while `open_core` and the close sites already know the exact moment of change.
- Impact: This is test-only. An exposure that opens and closes between two smoke ticks is missed. Changing exposure rules means editing the pilot's flag bookkeeping too.
- Fix direction: Emit `core_opened(foe)` and `core_closed(foe)` signals, and have the pilot connect to them.
- Acceptance check: SMOKE PASS, and no `flags.has("exposed")` polling remains.

### WCR-073: Cockpit view is three variables kept in sync by hand

- Status: open
- Issue: #21
- Severity: low
- Confidence: Confirmed
- Lens: Illegal states
- Also reported by: none
- Depends on: WCR-063
- Locations:
  - main.gd:56, 149-151, 419-422, 458-460, 1232-1233 (`finish(false)` hides both ship nodes but leaves `cockpit` true), 1245-1254; gameplay/smoke.gd:196
- Evidence: `cockpit` plus two node visibilities encode a two-state fact.
- Impact: After dying in cockpit view, `cockpit` is true while both ships are hidden, and the camera keeps the cockpit offset on the defeat screen. This is harmless today, but any new reader sees inconsistent values.
- Fix direction: Store a `view` enum and apply visibility only in `apply_view()`. Represent "hidden by defeat" as its own state.
- Acceptance check: `exterior.visible` and `cockpit_view.visible` are assigned only inside `apply_view()`.

### WCR-074: Score `phase` means "requested", and per-stem state is parallel arrays

- Status: fixed (PR #39)
- Issue: #16
- Severity: low
- Confidence: Smell
- Lens: Illegal states
- Also reported by: none
- Depends on: WCR-064
- Locations:
  - sound/score.gd:40, 51-54, 113-133, 211-228, 249-264, 283-297; tests/audio/fixture/main.gd:79-84, 133
- Evidence: `phase` is assigned before the change is applied, while the change may still be queued for the next beat. `_cur`, `_tgt`, `_rate` and `_players` are parallel arrays filled at different times.
- Impact: The logic is correct today, but anything that reads `phase` for ducking or telemetry during the beat wait gets the wrong answer.
- Fix direction: Add separate `requested_phase` and `playing_phase` fields, and one `Stem` object per stem.
- Acceptance check: After `set_phase("boss")`, `playing_phase` stays "combat" until the beat lands. The fixture reads no underscore fields.

### WCR-075: Bolt nodes are listed in main but owned by `fx`

- Status: open
- Issue: #21
- Severity: low
- Confidence: Smell
- Lens: Illegal states
- Also reported by: none
- Depends on: WCR-056, WCR-114
- Locations:
  - main.gd:78, 453-454 (`bolts.clear()` then `fx.clear()`), 1145-1148, 1150-1177; gameplay/effects.gd:46-51, 82-85
- Evidence: `fx.clear()` frees every child, including bolt nodes still listed in `main.bolts`.
- Impact: A lone `fx.clear()` leaves dangling references, and `move_bolts` crashes on the next frame. Nothing does this today.
- Fix direction: Give one owner both the bolt nodes and the bolt list.
- Acceptance check: Calling `fx.clear()` during flight causes no error.

### WCR-076: The smoke pilot stage machine sets paired fields in different places

- Status: fixed (PR #26)
- Issue: #12
- Severity: low
- Confidence: Smell
- Lens: Illegal states
- Also reported by: none
- Depends on: none
- Locations:
  - gameplay/smoke.gd:14-30, 67-79, 81-89, 116-142, 156-165
- Evidence: The first three stages set `stage` directly instead of calling `go()`, so `style` keeps its previous value. The `flags` dict is never cleared between replays. A `hold()` issued during `sampling` would freeze the benchmark window.
- Impact: This is test-only. A new stage can inherit the wrong pilot style, and benchmark numbers can be skewed.
- Fix direction: Make `go()` the only writer of `stage`, keep a per-stage style table, and clear `flags` on replay.
- Acceptance check: `grep -n 'stage = ' gameplay/smoke.gd` hits only inside `go()`.

### WCR-077: `hurt`, `dodge` and `ending` countdowns double as state flags

- Status: open
- Issue: #2
- Severity: low
- Confidence: Confirmed
- Lens: Sentinel values
- Also reported by: none
- Depends on: WCR-052
- Locations:
  - main.gd:67, 473, 546, 586, 891, 1218 (`hurt`); 68, 432-437, 474, 547, 601-602, 1214 (`dodge`); 97, 493, 1071, 1090, 1101, 1213 (`ending`)
- Evidence: `if hurt <= 0.0:` gates shield regen, `if dodge > 0.0:` grants invulnerability, and `if … ending > 0.0: return` blocks damage. `ending` also duplicates boss state (WCR-015).
- Impact: Every reader has to know what `> 0` means for each timer. The 0.42 dodge duration is repeated (see WCR-036).
- Fix direction: Expose named predicates (`is_dodging()`, `is_hurt()`, `is_boss_dying()`) and keep each duration as one constant.
- Acceptance check: The damage gate and the regen gate read predicates, not raw timers.

### WCR-078: Silence is the in-band value -60 dB, and 0.0 means "disabled" in FX rows

- Status: fixed (PR #39)
- Issue: #16
- Severity: low
- Confidence: Likely
- Lens: Sentinel values
- Also reported by: none
- Depends on: WCR-064
- Locations:
  - sound/score.gd:10 (`SIL`), 15-20, 27-36, 78, 129 (`if wait > 0.02`), 150 (`float(d[5]) > 0.0`), 216, 255 (`m[i] > SIL + 1.0`), 263, 296 (`<= SIL + 0.5`), 299 (`_duck < 0.0`); `_time_to_beat`
- Evidence: Whether a stem is active is decided by comparing its dB level with `SIL` plus a tolerance. `_time_to_beat` returns 0.0 both for "no clock" and for "on the beat now".
- Impact: A deliberate level at or below -59 dB never starts its stem. Changing `SIL` means revisiting each tolerance. Phase changes are not beat-quantized while the pad stem is silent.
- Fix direction: Give each stem an `active` flag separate from its gain, and have `_time_to_beat` return null or -1 when there is no clock.
- Acceptance check: Stems start and stop on `active`, and the `SIL + n` tolerances are gone.

### WCR-079: Empty string means "unset" in the score and smoke state

- Status: fixed (PR #39)
- Issue: #16
- Severity: low
- Confidence: Confirmed
- Lens: Sentinel values
- Also reported by: none (the HUD message part of SV-8 merged into WCR-003)
- Depends on: WCR-064
- Locations:
  - sound/score.gd:40 (`phase := ""`), 52-53 (`_want`, `_queued`), 122, 132, 225-227 (`phase = ""` to force a re-apply), 283-287
  - gameplay/smoke.gd:18 (`pending`), 21 (`sampling`), 71, 114, 125, 128, 141
  - main.gd:903 (`attack := ""`), 1283-1328 (`warning := ""`)
- Evidence: `_build_music` sets `_want = ""; phase = ""; set_phase(w)` to get past the `if p == phase and _queued == "": return` guard.
- Impact: `phase = ""` is not a real phase; it exists only to defeat the early return. Readers of `score.phase` before load see "", and the smoke state reads as "not sampling" or "nothing pending" through a magic value.
- Fix direction: Use an explicit `_applied: bool` or a nullable phase, and add explicit sampling and pending flags in smoke.
- Acceptance check: No `== ""` or `= ""` state checks remain in score.gd or smoke.gd.
- Scope of the #16 fix: the score (`phase`, `_want`, `_queued`) and the smoke `sampling` flag. The main.gd `attack := ""` and `warning := ""` locations stay open for #13 and #18, and the smoke `pending` capture label is only read while a capture `wait` is running. `tests/smoke/pilot_test.gd` counts the captures the pilot starts.

### WCR-080: Magic "long ago" timestamps (99.0) and a placeholder divisor (`leg_start := 1.0`)

- Status: open
- Issue: #18
- Severity: low
- Confidence: Likely
- Lens: Sentinel values
- Also reported by: none
- Depends on: WCR-062
- Locations:
  - ui/hud.gd:85, 87, 89 (`_evo_t`, `_drift_t`, `_cam_t := 99.0`), 866, 1149, 1153
  - main.gd:91, 487 (`leg_start := 1.0`), 1298 (`dist / leg_start`)
- Evidence: 99.0 stands for "animation not playing". `leg_start` starts at 1.0 only to avoid dividing by zero before launch.
- Impact: Safe only while animations last less than 99 s. A real `leg_start` near zero (spawning on top of a beacon) blows up the progress ratio.
- Fix direction: Use an explicit playing flag or a timer helper (see WCR-020). Use `maxf(leg_start, 1.0)` where it is divided.
- Acceptance check: No literal 99.0 remains. A zero-length leg gives a finite progress value.

### WCR-081: `cue()` uses `Vector3.INF` to mean "no position"

- Status: fixed (PR #39)
- Issue: #16
- Severity: low
- Confidence: Confirmed
- Lens: Sentinel values
- Also reported by: none
- Depends on: WCR-064
- Locations:
  - main.gd:247-249; callers without a position at 298, 439, 514, 579, 656, 714, 751, 1143, 1220, 1231; with a position at 703, 939, 963, 1025, 1037, 1058, 1074, 1083, 1098, 1102, 1186, 1190
- Evidence: `func cue(kind: String, pos := Vector3.INF)` then `pilot.position if not pos.is_finite() else pos`. `score.play_fx` defaults to `Vector3.ZERO`, a second convention on the same path.
- Impact: A computed position that is NaN or overflows silently falls back to the pilot's position.
- Fix direction: Split into `cue(kind)` and `cue_at(kind, pos)`, and use one "no position" convention.
- Acceptance check: `Vector3.INF` and `is_finite` no longer appear in main.gd.

### WCR-082: Controller labels rely on engine enum ordinals

- Status: fixed (PR #37)
- Issue: #14
- Severity: low
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: WCR-051
- Locations:
  - gameplay/controls.gd:6-15, 98-107, 118-132
- Evidence: `label_for` treats mouse buttons 1-3 specially, special-cases axes 4 and 5, and indexes parallel label arrays by raw enum values.
- Impact: Inserting an entry relabels valid bindings. An axis outside the handled cases indexes past the 4-entry stick array.
- Fix direction: Key the label maps by named Godot constants and fall back for unknown values.
- Acceptance check: Every stick axis, both triggers, the mouse buttons and the pad buttons show correct labels, and unknown values show a fallback.

### WCR-083: Unmatched smoke styles release all controls

- Status: fixed (PR #26)
- Issue: #12
- Severity: low
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: none
- Locations:
  - gameplay/smoke.gd:15, 75-79, 173, 185, 203, 207, 213, 221, 235, 268, 274, 282, 317-329
- Evidence: `nav`, `away`, `fight` and `boss` have handlers. `idle`, `hover` and any typo fall through, and `drive` releases all inputs.
- Impact: A typo in an active style silently stops steering or firing. `hover` does nothing different from idle.
- Fix direction: Make a typed `Style` enum with an explicit "released" behavior, and remove `hover` unless it gets a handler.
- Acceptance check: An invalid style is rejected, and each active style drives its intended controls.

### WCR-084: Smoke checkpoint names are repeated across guards and timing overrides

- Status: fixed (PR #26)
- Issue: #12
- Severity: low
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: none
- Locations:
  - gameplay/smoke.gd:9, 30, 58, 67-73, 159, 164, 172, 187-203, 212, 223-227, 234, 239-256, 267, 281
- Evidence: One-shot gates (`chase`, `quiet`, `cockpit`, `combat`, `dense`, `tele`, `armor`, `boss_close`, `exposed`, `boss_cockpit`) are written in both `flags.has(...)` and the matching writes. Capture settle times are keyed by name, with a silent 0.5 s fallback.
- Impact: A guard and write that disagree repeat a one-shot (toggling the camera twice, for example). A typo in a capture name captures before the panel finishes fading.
- Fix direction: Use named boolean fields for the gates and explicit settle durations on each capture.
- Acceptance check: Each checkpoint fires once, and each special capture waits its intended time.

### WCR-085: Burst mesh selection treats unknown kinds as spheres

- Status: open
- Issue: #21
- Severity: low
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: WCR-114
- Locations:
  - gameplay/effects.gd:12-28, 38-40, 46-49, 53-60; main.gd:1199
- Evidence: `mesh_for` treats `ring` as a torus and every other value, including the default `""`, as a sphere.
- Impact: A typo in the ring call creates a sphere that then expands as if it were a ring.
- Fix direction: Use a `Shape` enum (SPHERE, RING), and key the mesh cache by it.
- Acceptance check: A large burst with flashes on shows a torus plus spheres, and an invalid kind cannot make a fallback mesh.

### WCR-086: The stinger generator maps every non-victory value to defeat

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: WCR-116
- Locations:
  - sound/tools/music.py:315-318, 333-345, 359-360; sound/score.gd:23, 75-76, 257-260
- Evidence: The generator tests `kind == "victory"` and uses `kind` as the output filename. On the CLI, a mistyped job name matches nothing and exits successfully.
- Impact: A mistyped kind writes defeat music under the wrong filename, or silently generates nothing.
- Fix direction: Use a closed stinger table and validate requested jobs before generating anything.
- Acceptance check: A misspelled selection fails without writing a file.

### WCR-087: Choir vowel selection repeats closed preset names

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: WCR-116
- Locations:
  - sound/tools/music.py:57-64, 278-282, 288, 290
- Evidence: `formant_voice` indexes the presets `ah`, `oh` and `oo` by name. The rotation list has a fourth entry that `% 3` never reaches.
- Impact: A typo raises `KeyError` partway through generation, and the fourth rotation entry is dead.
- Fix direction: Pass the preset objects directly, and derive the rotation length from the list.
- Acceptance check: Every entry in the declared rotation is used.

### WCR-088: HUD keycap text doubles as a drawing command

- Status: open
- Issue: #18
- Severity: low
- Confidence: Confirmed
- Lens: Stringly-typed enums
- Also reported by: none
- Depends on: WCR-062
- Locations:
  - ui/hud.gd:431-456, 548-552
- Evidence: `_keycap` treats the exact strings `^` and `v` as instructions to draw arrows.
- Impact: Changing the arrow glyph sends it down the text path and changes its size.
- Fix direction: Use typed keycap variants (UP, DOWN, TEXT) with a separate label.
- Acceptance check: The display label can change without affecting how the arrows draw.

### WCR-089: Combat orientation repeats the pole fallback in five places

- Status: open
- Issue: #21
- Severity: low
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-114
- Locations:
  - main.gd:813-815, 934, 1022; gameplay/effects.gd:49, 61
- Evidence: Five sites each switch to a fallback up vector when `abs(y) >= 0.98`.
- Impact: Fixing near-vertical orientation in one place leaves the others behaving differently.
- Fix direction: Add one shared `safe_up(dir)` helper.
- Acceptance check: Directions on both sides of the threshold give consistent, finite bases at all sites.

### WCR-090: Initialization and updates repeat the same flight baseline values

- Status: open
- Issue: #2
- Severity: low
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-063
- Locations:
  - main.gd:144, 496 (menu FOV `63.0`, set twice), 506, 509, 592-593 (launch speed), 810 (wingman scale)
- Evidence: The same literals are used at init and at update.
- Impact: Retuning one site makes launch speed, wingman size or the menu framing jump at the next handoff.
- Fix direction: Name `MENU_FOV`, `LAUNCH_SPEED` and `WING_SCALE`.
- Acceptance check: Retune each one once, and cold start and return-to-title match.

### WCR-091: Effect envelopes repeat their own dimensions and lifetimes

- Status: open
- Issue: #21
- Severity: low
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-114, WCR-062
- Locations:
  - gameplay/effects.gd:53-57, 69-77; main.gd:129-134, 777, 954-956; ui/hud.gd:865-870, 1368-1375
- Evidence: The shock ring sets `life` and `duration` to separate copies of 0.56. The blur divides five taps by a hard-coded 0.2. The halo uses 23.0 in two places. The HUD repeats its evolution lifetime.
- Impact: Retuning one copy starts an effect partway through, shifts brightness, or makes a HUD animation jump.
- Fix direction: Derive normalization and timing from one local parameter per effect.
- Acceptance check: Changing one parameter per effect keeps it continuous from first frame to cutoff.

### WCR-092: HUD layout measures with values separate from the drawing

- Status: open
- Issue: #18
- Severity: low
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-062
- Locations:
  - ui/hud.gd:568-578, 998-1016, 1172-1178, 1203-1216, 1228-1230, 1289-1294, 1305-1317
- Evidence: List clipping, waypoint plates, vitals rows, power chips, the speed ruler and message wrapping each measure with numbers separate from the ones used to draw.
- Impact: Typography or geometry changes clip text, misplace hit regions or mis-size panels.
- Fix direction: Compute layout metrics once per widget and reuse them for drawing, measuring and hit testing.
- Acceptance check: Change font tracking and row counts. Labels still fit, lists stay clickable, and ruler ends stay aligned.

### WCR-093: HUD defaults spell the mission identity and shield-down threshold separately

- Status: open
- Issue: #18
- Severity: low
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none (the missing `mission` and `location` producer is part of WCR-002)
- Depends on: WCR-062
- Locations:
  - ui/hud.gd:650, 667, 727, 735, 757, 760, 764, 1102-1103 (mission and location fallbacks), 1189, 1329 (two separate `0.02` shield thresholds)
- Evidence: Each screen supplies its own fallback names, and the shield tint and the "SHIELDS DOWN" text use separate thresholds.
- Impact: Renaming the mission changes some screens and not others. The shield text and the indicator can disagree.
- Fix direction: Supply the mission identity once, and compute `shields_down` once.
- Acceptance check: Rename the mission and change the threshold, and every screen agrees.

### WCR-094: Procedural sampling counts are repeated in dependent formulas

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-065
- Locations:
  - art/ships/enemy_ship.gd:170-172, 199-202; art/ships/boss_ship.gd:149-153, 157-167; ui/hud.gd:1300-1302
- Evidence: The boss tendril Bezier uses 22 segments while the radius loop assumes 23 points and normalizes by 22. The message wrap cap is written separately from the index of the last line.
- Impact: Changing a resolution produces incomplete rings, mismatched tube arrays or an invalid truncation index.
- Fix direction: Derive denominators from the declared count or the generated array.
- Acceptance check: Change each count independently. Rings stay full, arrays match, and the ellipsis lands on the last visible line.

### WCR-095: Offline sky dimensions are repeated in lattice and moon math

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-115
- Locations:
  - art/cosmos/source/vault.cpp:31-38, 173-176, 188
- Evidence: The lattice repeats 128³ along with its mask and bit-shift values. The moon radius `.041f` appears twice.
- Impact: Resizing at one site corrupts addressing or mismatches the moon's shading and silhouette.
- Fix direction: Make one `constexpr` lattice dimension with derived masks, and one moon-radius constant.
- Acceptance check: Change each one once, indexing stays in bounds, and the moon's lit limb matches its silhouette.

### WCR-096: Carrier texture channels and asset names are matched by hand

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-115
- Locations:
  - art/cosmos/source/panelling.py:15-22, 56-59; art/cosmos/carrier.gd:4-5, 143-145; art/cosmos/plates.gdshader:3-10
- Evidence: The tile assumes four 256 px columns in 1024 px. Python packs paint, height and gloss into RGB, and the shader decodes that order on its own. The output filename and the preload path are written separately.
- Impact: Resizing leaves gaps, a channel swap feeds height into albedo, and a rename loads the stale image.
- Fix direction: Derive column bounds from the tile size, and document the channel map and path in one small contract that both sides read.
- Acceptance check: Bake at a different size, and coverage and channel meaning stay correct in engine.

### WCR-097: App icon boundaries and output scale have separate sources

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Shared secrets
- Also reported by: none
- Depends on: WCR-115
- Locations:
  - art/brand/build_icon.py:14-18, 31-33, 41-53, 74-77, 86-98, 131-132, 156-167, 171-172; export_presets.cfg:22
- Evidence: Coordinates assume a 1024-unit canvas, separate from `OUT`. The mask and the rim each define the same squircle. The ICNS path relies on a manual conversion.
- Impact: Changing `OUT` crops the design. Editing one squircle misaligns the rim. A renamed output leaves export using a stale icon.
- Fix direction: Separate design units from output pixels, derive the mask and rim from one contour, and centralize the icon paths.
- Acceptance check: Render at a different resolution, and the silhouette, rim and transparent corners scale together.

### WCR-098: The HUD's required drawing control is guarded twice

- Status: open
- Issue: #18
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-050
- Locations:
  - ui/hud.gd:55, 107-112, 190-192, 286-287, 1385-1387
- Evidence: `_init()` always creates `_c`, and nothing clears it, yet `present()` and `_process()` null-check it.
- Impact: A broken construction invariant would silently suppress input or redraws.
- Fix direction: Access the typed field directly.
- Acceptance check: Title redraw, hover and select, and flight updates all work with the guards removed.

### WCR-099: Menu rendering parses two row formats the game never sends

- Status: open
- Issue: #18
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-050
- Locations:
  - ui/hud.gd:12, 585-601, 616-618, 628-629; main.gd:258-271; gameplay/controls.gd:87-96
- Evidence: `_draw_list()` supports tab-separated values and `#` headings, but every producer sends plain labels. A heading row would also get a hit rectangle.
- Impact: Dead branches complicate list rendering, and a heading added through the documented format becomes selectable.
- Fix direction: Render plain rows. If headings are needed later, use explicit row data (see WCR-017).
- Acceptance check: Every menu keeps its wording and selection behavior.

### WCR-100: The template cache treats owned nodes as possibly freed

- Status: fixed (PR #35)
- Issue: #15
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-066
- Locations:
  - art/models.gd:22, 27-43, 73-78
- Evidence: Templates are detached, owned by the factory and freed only at predelete, yet teardown checks `is_instance_valid(t)`.
- Impact: The guard hides the ownership rule and would silently accept a premature free.
- Fix direction: Free the templates directly.
- Acceptance check: Building each kind, resetting and exiting produces no orphan or invalid-free diagnostics.

### WCR-101: Boss reveal and enemy damage flash read metadata that nothing writes

- Status: fixed (PR #35)
- Issue: #15
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-066
- Locations:
  - art/models.gd:11-13; art/ships/boss_ship.gd:6-7, 252-260; art/ships/enemy_ship.gd:223; main.gd:534, 1048-1084, 1179-1195
- Evidence: No caller sets the `unfurl` or `hurt` metadata, so both damage flashes always read 0.
- Impact: The art code promises a hit flash that gameplay never drives. Missing wiring looks like a zero-strength flash.
- Fix direction: Remove the unused inputs, or pass typed hit state from `hit()` and `hit_boss()`.
- Acceptance check: The boss still unfolds over 8 s. If the flash is wired, a hit pulses the shader value back to 0.

### WCR-102: Mesh builders accept incomplete geometry as a silent no-op

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-065
- Locations:
  - art/ships/mesh_kit.gd:55-68, 72-85, 245-250
- Evidence: Input that is too short returns silently, `row_center()` divides by 1 for an empty row, and `commit()` returns an empty mesh for zero indices.
- Impact: A malformed generator edit makes a part vanish while construction carries on.
- Fix direction: Validate dimensions and required materials at the builder boundary, and keep the handling for legitimate degenerate triangles.
- Acceptance check: Shipped meshes are unchanged, and an empty required mesh fails with its generator named.

### WCR-103: Ship mesh helpers expose topology and callback options with no callers

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-065
- Locations:
  - art/ships/mesh_kit.gd:81, 88, 120-125, 198-218, 245-247, 264
- Evidence: Every `grid()` call passes `closed = true`, and every blade or tube passes a color callback, yet both are optional.
- Impact: The open-grid path is untested, and an optional callback can hide a missing shader-mask callback.
- Fix direction: Make the closed topology and the blade and tube callbacks required.
- Acceptance check: Surface counts, winding and color channels match before and after.

### WCR-104: Impossible survey states silently skip beacon work

- Status: open
- Issue: #20
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-054
- Locations:
  - main.gd:219-222, 485, 503-517, 643-645, 664-693, 695-712
- Evidence: `place_beacon()` and `navigate()` return early for leg indexes that cannot occur.
- Impact: If a future transition leaves flight active with the route exhausted and no gate timer, navigation stalls silently.
- Fix direction: Assert a valid leg index (or fold this into the `Survey` object from WCR-016).
- Acceptance check: The third beacon starts the countdown. An exhausted route without a countdown raises an invariant failure.

### WCR-105: Input treats menu rows as possibly absent in valid menu modes

- Status: open
- Issue: #19
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-050
- Locations:
  - main.gd:255-271, 394-396; gameplay/controls.gd:87-96
- Evidence: Every reachable menu mode has rows, yet input returns early when the list is empty. The empty list is only legitimate during flight.
- Impact: A new menu mode with no rows wired silently disables keyboard and pad input.
- Fix direction: Require rows at the active-menu boundary, and keep the empty list for flight only.
- Acceptance check: A new menu mode without rows produces a diagnostic.

### WCR-106: Boss death cleanup guards a telegraph line that must exist

- Status: fixed (PR #36)
- Issue: #13
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-059
- Locations:
  - main.gd:970-989, 1025-1034, 1048-1076, 1099-1107
- Evidence: The boss can only die after a telegraph has created `foe.line`, yet the death branch null-checks it.
- Impact: The guard silently accepts a broken telegraph lifecycle.
- Fix direction: Require the line in death cleanup, and keep the null handling for cleanup before the first telegraph.
- Acceptance check: Beating the boss frees the line, and a reset before the first attack still cleans up.

### WCR-107: Audio setup probes for types fixed by the project

- Status: fixed (PR #27)
- Issue: #7
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-009
- Locations:
  - sound/score.gd:172-179 (limiter class chosen by string, `ceiling_db` probed), 213-219 (`"loop" in s`); project.godot:8; tests/audio/fixture/project.godot:6
- Evidence: Both projects pin Godot 4.8, and every stem is `.ogg`.
- Impact: A mismatch leaves audio running with no peak protection or no looping, and nothing reports it.
- Fix direction: Instantiate the limiter directly, and assert that each stem is an `AudioStreamOggVorbis`.
- Acceptance check: The fixture finds the Master limiter and reports that all 12 stems wrap.

### WCR-108: Offline filter sweep silently falls back to a static filter

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-116
- Locations:
  - sound/tools/dsp.py:36-43; sound/tools/music.py:121; sound/tools/sfx.py:34, 51, 71, 78, 118, 132
- Evidence: Every caller passes 5 or 6 bands and a varying cutoff, yet the helper defaults the band count and falls back to a static low-pass. With `nb = 0` the fallback indexes an empty array.
- Impact: A bad authoring change erases a sweep, or fails with an unrelated index error.
- Fix direction: Require the band count and validate the sweep, and call `lp()` explicitly for constant filtering.
- Acceptance check: Current bakes are sample-identical, and invalid input gives a direct error.

### WCR-109: Pad voicing contains a permanently disabled alternate (`if False`)

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-116
- Locations:
  - sound/tools/music.py:102
- Evidence: `if False` gates the root-note voicing.
- Impact: Editing the dormant voicing appears to change the bake but does nothing.
- Fix direction: Keep only the active expression.
- Acceptance check: The pad renders sample-identical.

### WCR-110: Brass phrases have an unused beat argument and a dead interval

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-116
- Locations:
  - sound/tools/music.py:241-245
- Evidence: No call passes `beats`, and the function ignores it. Both interval expressions evaluate to -5, and one is gated by `if False`.
- Impact: Changing either one has no effect.
- Fix direction: Remove the argument and write the interval directly.
- Acceptance check: The brass stem renders sample-identical.

### WCR-111: The stinger generator computes a disabled, unused fade

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-116
- Locations:
  - sound/tools/music.py:341-344
- Evidence: The fade expression is behind `if False`, and `fade` is never applied to `buf`.
- Impact: Editing the apparent envelope cannot change the tail.
- Fix direction: Delete it, or apply an intentional envelope as a deliberate audio change.
- Acceptance check: Both stingers render sample-identical after removal.

### WCR-112: Player-shot modulation keeps an unreachable phase formula

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-116
- Locations:
  - sound/tools/sfx.py:22
- Evidence: `if False` disables `f * 1.5 * t`.
- Impact: Changes to the disabled path never reach the shot bank.
- Fix direction: Keep the integrated-phase formula only.
- Acceptance check: All three shot variants render sample-identical.

### WCR-113: Evolution impact keeps a discarded alternate waveform

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Speculative optionality
- Also reported by: none
- Depends on: WCR-116
- Locations:
  - sound/tools/sfx.py:81-83, 93
- Evidence: `boom` is computed, cleared and then rotated behind `if False`. The final mix uses `b`.
- Impact: Wasted work, and an easy place to edit the wrong waveform.
- Fix direction: Remove the discarded waveform.
- Acceptance check: The evolution effect renders sample-identical.

### WCR-114: Effect lifetime and cleanup lack direct tests

- Status: open
- Issue: #21
- Severity: low
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - gameplay/effects.gd:12, 38, 46, 53, 66, 82
- Evidence: Meshes are cached, bolt styles differ, and timed particles are removed by reverse iteration and deferred frees. Nothing observes child counts or reuse.
- Impact: Effects can become indistinguishable, or orphan nodes can pile up across replays.
- Fix direction: Use an isolated effects scene with seeded randomness and fixed steps.
- Acceptance check: Equal requests reuse one mesh, every timed effect expires, and `clear()` leaves no children.

### WCR-115: Offline art generation and shader sampling share untested formats

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - art/cosmos/source/vault.cpp:187; art/cosmos/source/bake.py:9, 18; art/cosmos/source/panelling.py:12, 52; art/cosmos/heavens.gdshader:3; art/cosmos/plates.gdshader:3; art/world.gd:11; art/cosmos/carrier.gd:137; art/brand/build_icon.py:167; export_presets.cfg:22
- Evidence: Verification only consumes the committed assets and never regenerates them.
- Impact: A generator refactor silently changes sky alignment, panel channels or the icon, and nobody notices until the next rebuild.
- Fix direction: Add Python `unittest` tests for small bakes in temporary directories, checking byte layout, the seam, channel meaning and icon properties.
- Acceptance check: Low-resolution outputs keep their dimensions and channel meaning, and the tiles repeat at their edges.

### WCR-116: Offline DSP changes bypass both verification paths

- Status: fixed (PR #38)
- Issue: #17
- Severity: low
- Confidence: Confirmed
- Lens: Characterization-test gaps
- Also reported by: none
- Depends on: none
- Locations:
  - sound/tools/dsp.py:7, 25, 36, 51, 67, 80, 96, 103; sound/tools/music.py:14, 19, 348; sound/tools/sfx.py:5, 146; tests/audio/run.sh:6
- Evidence: The fixture deletes `sound/tools` and tests only the baked bank.
- Impact: A DSP refactor can change loop length, panning, normalization or onset timing while the old bank keeps passing.
- Fix direction: Add small, seeded Python `unittest` fixtures for the oscillator, filter, envelope, pan and wraparound, plus temporary WAV and Ogg output checks.
- Acceptance check: An impulse across the loop boundary lands in the expected samples, and generated files keep their frame count, rate and channels.


## Merge log

| Raw ID | Final ID | Note |
|---|---|---|
| IT-1 | WCR-001 |  |
| IT-2 | WCR-002 |  |
| IT-3 | WCR-010 |  |
| IT-4 | WCR-011 |  |
| IT-5 | WCR-012 |  |
| IT-6 | WCR-013 |  |
| IT-7 | WCR-069 |  |
| IT-8 | WCR-070 |  |
| IE-1 | WCR-003 | raised from medium to high: confirmed live bug |
| IE-2 | WCR-071 |  |
| IE-3 | WCR-072 |  |
| IS-1 | WCR-014 |  |
| IS-2 | WCR-015 |  |
| IS-3 | WCR-001 | duplicate of IT-1: same shared enemy Dictionary; medium vs high, kept high |
| IS-4 | WCR-004 | raised from medium to high: confirmed live bug (orchestrator re-traced main.gd:557, 1191) |
| IS-5 | WCR-016 |  |
| IS-6 | WCR-017 |  |
| IS-7 | WCR-005 | raised from medium to high: confirmed live bug (orchestrator re-traced player_ship.gd:315) |
| IS-8 | WCR-073 |  |
| IS-9 | WCR-018 | primary; IS-9 was low, kept medium from SE-11/SS-8. IS-9's wave and power parts are tracked in WCR-030 and WCR-021 |
| IS-10 | WCR-010 | duplicate of IT-3: InputMap mirror and apply(13) fix-up; low vs medium, kept medium |
| IS-11 | WCR-074 |  |
| IS-12 | WCR-075 |  |
| IS-13 | WCR-076 |  |
| SV-1 | WCR-019 |  |
| SV-2 | WCR-020 |  |
| SV-3 | WCR-001 | duplicate of IT-1: `{}` no-target goes away with typed Foe|null; low/medium vs high, kept high |
| SV-4 | WCR-077 |  |
| SV-5 | WCR-017 | duplicate of IS-6: rebinding -1 replaced by settings-page enum; low vs medium, kept medium |
| SV-6 | WCR-010 | duplicate of IT-3: signed-int encoding in ACTIONS; low vs medium, kept medium |
| SV-7 | WCR-078 |  |
| SV-8 | WCR-079 | HUD message portion is a duplicate of IE-1 and is tracked in WCR-003; score and smoke parts kept here |
| SV-9 | WCR-080 |  |
| SV-10 | WCR-081 |  |
| SE-1 | WCR-014 | duplicate of IS-1: phase and mode strings; IS-1's single flow enum fixes both |
| SE-2 | WCR-021 |  |
| SE-3 | WCR-022 |  |
| SE-4 | WCR-010 | duplicate of IT-3: AXIS_ROWS and apply(13) by row position |
| SE-5 | WCR-082 |  |
| SE-6 | WCR-017 | duplicate of IS-6: choose() decodes menu rows by index |
| SE-7 | WCR-023 |  |
| SE-8 | WCR-015 | duplicate of IS-2: boss mode strings; one boss state enum fixes both |
| SE-9 | WCR-024 |  |
| SE-10 | WCR-025 |  |
| SE-11 | WCR-018 | duplicate of IS-9: boss plate tuning in independent tables |
| SE-12 | WCR-026 |  |
| SE-13 | WCR-011 | duplicate of IT-4: MIX columns tied to stem positions |
| SE-14 | WCR-027 |  |
| SE-15 | WCR-083 |  |
| SE-16 | WCR-061 | duplicate of CT-13: unknown pilot profile takes novice/early-exit path; low vs medium, kept medium |
| SE-17 | WCR-084 |  |
| SE-18 | WCR-085 |  |
| SE-19 | WCR-069 | duplicate of IT-7: HUD fade-group string keys in parallel dicts |
| SE-20 | WCR-069 | duplicate of IT-7: HUD meter keys as dispatch |
| SE-21 | WCR-041 | duplicate of SS-27: cockpit screen numeric IDs and shader fallback; low vs medium, kept medium |
| SE-22 | WCR-086 |  |
| SE-23 | WCR-087 |  |
| SE-24 | WCR-088 |  |
| SS-1 | WCR-006 |  |
| SS-2 | WCR-010 | duplicate of IT-3: AXIS_ROWS by row order |
| SS-3 | WCR-010 | duplicate of IT-3: boost fallback at row 13 |
| SS-4 | WCR-017 | duplicate of IS-6: menu row order doubles as dispatch |
| SS-5 | WCR-028 |  |
| SS-6 | WCR-029 |  |
| SS-7 | WCR-030 |  |
| SS-8 | WCR-018 | duplicate of IS-9: boss stage definitions and plate counts parallel |
| SS-9 | WCR-025 | duplicate of SE-10: attack properties across keyed lookups |
| SS-10 | WCR-031 |  |
| SS-11 | WCR-032 |  |
| SS-12 | WCR-033 |  |
| SS-13 | WCR-034 |  |
| SS-14 | WCR-035 |  |
| SS-15 | WCR-036 |  |
| SS-16 | WCR-021 | duplicate of SE-2: power ordinal and label arrays |
| SS-17 | WCR-089 |  |
| SS-18 | WCR-037 |  |
| SS-19 | WCR-019 | duplicate of SV-1: projection absence as screen coordinate; low vs medium, kept medium |
| SS-20 | WCR-038 |  |
| SS-21 | WCR-090 |  |
| SS-22 | WCR-091 |  |
| SS-23 | WCR-092 |  |
| SS-24 | WCR-093 |  |
| SS-25 | WCR-039 |  |
| SS-26 | WCR-040 |  |
| SS-27 | WCR-041 | primary; SE-21 (low) merged, kept medium |
| SS-28 | WCR-042 |  |
| SS-29 | WCR-094 |  |
| SS-30 | WCR-007 |  |
| SS-31 | WCR-011 | duplicate of IT-4: mix and clock by stem position, FADE parallel table |
| SS-32 | WCR-043 |  |
| SS-33 | WCR-044 |  |
| SS-34 | WCR-045 |  |
| SS-35 | WCR-095 |  |
| SS-36 | WCR-096 |  |
| SS-37 | WCR-097 |  |
| SS-38 | WCR-046 |  |
| SO-1 | WCR-008 |  |
| SO-2 | WCR-047 |  |
| SO-3 | WCR-002 | duplicate of IT-2: same untyped HUD frame and defaulting readers; medium vs high, kept high |
| SO-4 | WCR-002 | duplicate of IT-2: phantom HUD keys with no producer; medium vs high, kept high |
| SO-5 | WCR-098 |  |
| SO-6 | WCR-099 |  |
| SO-7 | WCR-023 | duplicate of SE-7: invalid ship kind returns empty node |
| SO-8 | WCR-040 | duplicate of SS-26: binder skips missing evolution pivots |
| SO-9 | WCR-100 |  |
| SO-10 | WCR-101 |  |
| SO-11 | WCR-102 |  |
| SO-12 | WCR-103 |  |
| SO-13 | WCR-104 |  |
| SO-14 | WCR-105 |  |
| SO-15 | WCR-106 |  |
| SO-16 | WCR-048 |  |
| SO-17 | WCR-107 |  |
| SO-18 | WCR-026 | duplicate of SE-12: unknown cue and phase silently dropped; low vs medium, kept medium |
| SO-19 | WCR-108 |  |
| SO-20 | WCR-109 |  |
| SO-21 | WCR-110 |  |
| SO-22 | WCR-111 |  |
| SO-23 | WCR-112 |  |
| SO-24 | WCR-113 |  |
| CT-1 | WCR-049 |  |
| CT-2 | WCR-050 |  |
| CT-3 | WCR-051 |  |
| CT-4 | WCR-052 |  |
| CT-5 | WCR-053 |  |
| CT-6 | WCR-054 |  |
| CT-7 | WCR-055 |  |
| CT-8 | WCR-056 |  |
| CT-9 | WCR-057 |  |
| CT-10 | WCR-058 |  |
| CT-11 | WCR-059 |  |
| CT-12 | WCR-060 |  |
| CT-13 | WCR-061 |  |
| CT-14 | WCR-062 |  |
| CT-15 | WCR-063 |  |
| CT-16 | WCR-114 |  |
| CT-17 | WCR-009 |  |
| CT-18 | WCR-064 |  |
| CT-19 | WCR-065 |  |
| CT-20 | WCR-066 |  |
| CT-21 | WCR-115 |  |
| CT-22 | WCR-116 |  |
| CT-23 | WCR-067 |  |
| CT-24 | WCR-068 |  |
