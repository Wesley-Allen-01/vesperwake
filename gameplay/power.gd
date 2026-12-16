extends RefCounted
# Power modes shared by flight, HUD data, main and the smoke pilot.

enum Mode { BALANCED, ENGINES, SHIELDS, WEAPONS }

# Indexed by Mode. HUD labels.
const LABELS := ["BAL", "ENG", "SHD", "WPN"]
const ANNOUNCE := ["Balanced power", "Engines prioritized", "Shields prioritized", "Weapons prioritized"]

static func next(mode: Mode) -> Mode:
	return ((int(mode) + 1) % LABELS.size()) as Mode

static func label(mode: Mode) -> String:
	return LABELS[mode]

static func announcement(mode: Mode) -> String:
	return ANNOUNCE[mode]
