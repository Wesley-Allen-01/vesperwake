# Project goal

Build an original, single-player 3D space combat game for the owner's M2 MacBook Pro. This is a personal project with a **$0 budget**. Aim for studio-quality art direction and the most beautiful real-time visuals this Mac can sustain while keeping flight responsive and combat readable.

The player leads a squadron in an experimental fighter bonded to alien technology. A peaceful flight through a spectacular star system becomes a fight against a biomechanical invasion. Tell the story through what the player sees, hears, and does. Use the arcade invasion premise as inspiration and give the game its own name, designs, and mechanics.

## First playable milestone

Build one polished, replayable mission before expanding the campaign.

1. Establish the visual direction with original concept art for the hero ship, invaders, cockpit, and opening vista. Use it as a reference for in-engine work.
2. Build one handcrafted star system and a detailed, animated fighter. Let the player launch from a carrier, explore freely, and witness the invasion without giving up control.
3. Support six-degree-of-freedom flight, assisted handling with optional inertial drift, cockpit and chase cameras, and remappable keyboard/mouse and controller inputs.
4. Deliver a complete encounter with predictive aiming, evasive maneuvers, and power management across engines, shields, and weapons. Let the player absorb alien technology that visibly changes the ship and how it plays.
5. Finish with a large boss encounter, a clear outcome, and a way to retry or replay. Include a cinematic menu, adaptive HUD, dynamic music, and spatial audio.

## Visual direction

- Combine tactile materials and believable lighting with surreal cosmic landscapes. Give each region its own palette. Use darkness and quiet stretches to make scale and color count.
- Make human engineering and alien biology recognizable by silhouette and motion. Show the ship's evolution through moving geometry, surface changes, and thruster behavior.
- Keep threats, targets, and flight direction legible against bright effects. Fade unnecessary HUD elements during exploration. Make camera shake, motion blur, and flashes adjustable.

## Development and verification

- Start with Godot 4, Forward+ and Metal. Use Blender for original models and animation. Use free tools and appropriately licensed assets, and record attribution where required.
- Test early on the target Mac with its 10-core GPU and 16 GB of unified memory. Measure frame times and memory use during both quiet flight and dense combat. Record the resolution and settings with results. Choose quality settings from measured performance.
- Judge visuals in motion and in unedited gameplay captures from both cameras. Check silhouettes, lighting, HUD readability, and control response during the busiest effects.
- Every PR is reviewed before it is opened by a model from the other family than its author (Claude and Codex review each other's work). Record the reviewer and verdict in the PR's `## Review` section. CI (`test` and `pr-hygiene`) must pass on a branch that is up to date with `main` before merging. See `docs/adr/0002-linux-ci.md`.
- Before calling the milestone complete, launch the exported native macOS app outside the editor, play through the mission, and verify defeat, retry, victory, and replay. Report untested hardware or paths explicitly.

## Longer-term direction

Expand toward five to eight customizable ships, interconnected star systems, destructible environments, and rare capital ship battles. Combine persistent upgrades and visible repairs with temporary randomized evolutions. Let the invasion adapt to player tactics and transform familiar places. Add expeditions, endless survival, boss rush, challenges, free flight, and photo mode as the campaign grows.

## Working with the owner

Take creative and technical ownership. Preserve the surprise of major reveals and share meaningful milestones. Resolve routine choices independently. Raise genuine blockers or consequential changes to scope, and keep all work within the zero-cost budget.

## Agent orchestration

The lead agent coordinates and does not implement. It scopes work, delegates implementation and verification to Claude and Codex, reviews results, coordinates integration, and reports status.

Child agents complete one scoped task. Match the model to difficulty. Use Haiku 5.5 or GPT-6.2 Sol low for easy tasks, Sonnet 5.5 or GPT-6.2 Sol medium for typical tasks, and reserve GPT-6.3 Astra or Opus 5.5 for genuinely hard tasks.

Avoid duplicate work. Before each batch and at every handoff, check provider usage and reset times. If a provider has 20% or less left in any relevant window, reserve that provider for wrap-up. Keep enough Codex capacity for coordination. If telemetry is unavailable, disclose it and use small bounded tasks.

Stay within included usage with no paid overflow. Before stopping, save a resumable handoff covering completed work, tests, remaining issues, and the next step.

## Agent skills

### Issue tracker

Issues live in GitHub Issues for Wesley-Allen-01/vesperwake, managed with the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default labels are used as-is: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root, created lazily. See `docs/agents/domain.md`.
