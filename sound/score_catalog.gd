extends RefCounted
## Score IDs and playback policy. The bank manifest owns tempo and generated filenames.

enum StemId { PAD, AIR, BELLS, PULSE, DRUMS, BASS, ARP, STRINGS, BRASS, BOSS_DRONE, BOSS_CHOIR, BOSS_DRUMS }
enum Cue { SHOT, ENEMY_SHOT, HIT, KILL, BOOST, EVOLVE, DAMAGE, BOSS, LAUNCH, UI }
enum Phase { UNSET, MENU, FLIGHT, COMBAT, BOSS, VICTORY, DEFEAT }
enum Cut { IMMEDIATE, NEXT_BEAT }
const CLOCK_STEM := StemId.PAD
const BANK_DIR := "res://sound/bank/"
const MANIFEST_PATH := "res://sound/bank.json"

class SfxSpec:
	var volume_db: float
	var unit_size: float
	var cooldown: float
	var pitch_jitter: float
	var spatial: bool
	var duck: Variant
	var files: PackedStringArray

	func _init(gain: float, distance: float, cooldown_s: float, jitter: float,
			is_spatial: bool, duck_db: Variant = null) -> void:
		volume_db = gain
		unit_size = distance
		cooldown = cooldown_s
		pitch_jitter = jitter
		spatial = is_spatial
		duck = duck_db

class PhaseSpec:
	# A stem is active when its ID is present in the mix, at any gain.
	var levels: Dictionary[StemId, float]
	var fade: float
	var cut: Cut
	var stinger: Variant

	func _init(mix: Dictionary[StemId, float], seconds: float, policy := Cut.IMMEDIATE) -> void:
		levels = mix
		fade = seconds
		cut = policy

var cues: Dictionary[Cue, SfxSpec] = {
	Cue.SHOT: SfxSpec.new(-6.0, 14.0, 0.035, 0.06, true),
	Cue.ENEMY_SHOT: SfxSpec.new(-4.0, 60.0, 0.05, 0.08, true),
	Cue.HIT: SfxSpec.new(-4.0, 70.0, 0.035, 0.07, true),
	Cue.KILL: SfxSpec.new(-2.0, 150.0, 0.06, 0.05, true, -2.0),
	Cue.BOOST: SfxSpec.new(-5.0, 16.0, 0.3, 0.02, true),
	Cue.EVOLVE: SfxSpec.new(-3.0, 20.0, 0.5, 0.0, true, -3.0),
	Cue.DAMAGE: SfxSpec.new(-3.0, 14.0, 0.12, 0.05, true, -3.0),
	Cue.BOSS: SfxSpec.new(0.0, 350.0, 0.5, 0.0, true, -5.0),
	Cue.LAUNCH: SfxSpec.new(-3.0, 30.0, 1.0, 0.0, true),
	Cue.UI: SfxSpec.new(-8.0, 1.0, 0.04, 0.03, false),
}

var phases: Dictionary[Phase, PhaseSpec] = {
	Phase.MENU: PhaseSpec.new({
		StemId.PAD: -3.0, StemId.AIR: -9.0, StemId.BELLS: -7.0,
	}, 3.0),
	Phase.FLIGHT: PhaseSpec.new({
		StemId.PAD: -5.0, StemId.AIR: -8.0, StemId.BELLS: -9.0,
		StemId.PULSE: -16.0,
	}, 4.5),
	Phase.COMBAT: PhaseSpec.new({
		StemId.PAD: -16.0, StemId.BELLS: -22.0, StemId.DRUMS: -5.0,
		StemId.BASS: -6.0, StemId.ARP: -8.0, StemId.STRINGS: -8.0,
		StemId.BRASS: -7.0,
	}, 1.3, Cut.NEXT_BEAT),
	Phase.BOSS: PhaseSpec.new({
		StemId.AIR: -14.0, StemId.BOSS_DRONE: -4.0, StemId.BOSS_CHOIR: -6.0,
		StemId.BOSS_DRUMS: -4.0,
	}, 2.2, Cut.NEXT_BEAT),
	Phase.VICTORY: PhaseSpec.new({
		StemId.PAD: -6.0, StemId.AIR: -12.0, StemId.BELLS: -6.0,
	}, 2.5),
	Phase.DEFEAT: PhaseSpec.new({
		StemId.AIR: -10.0,
	}, 1.5),
}

var beat_seconds: float
var stems: Dictionary[StemId, String] = {}
var paths: PackedStringArray
var error := ""

## `manifest` is the parsed bank manifest; tests pass their own, the game reads MANIFEST_PATH.
func _init(manifest: Variant = null) -> void:
	var data = manifest if manifest != null else JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not data is Dictionary or not (data.get("bpm") is float or data.get("bpm") is int) or data["bpm"] <= 0:
		error = "missing or invalid bank manifest tempo"
		return
	beat_seconds = 60.0 / data["bpm"]
	for section in ["stems", "cues", "stingers"]:
		if not data.get(section) is Dictionary:
			error = "missing or invalid bank manifest section: " + section
			return

	for key in StemId:
		if not data["stems"].has(key.to_lower()):
			error = "bank manifest has no stem: " + key.to_lower()
			return
	for key in Cue:
		if not data["cues"].has(key.to_lower()):
			error = "bank manifest has no cue: " + key.to_lower()
			return
	for key: String in data["stems"]:
		if not StemId.has(key.to_upper()):
			error = "bank manifest has an unknown stem: " + key
			return
	for key: String in data["cues"]:
		if not Cue.has(key.to_upper()):
			error = "bank manifest has an unknown cue: " + key
			return

	for key in StemId:
		var file = data["stems"][key.to_lower()]
		if not _add_path(file, ".ogg"):
			return
		stems[StemId[key]] = file
	for key in Cue:
		var files = data["cues"][key.to_lower()]
		if not files is Array or files.is_empty():
			error = "no variants for cue " + key.to_lower()
			return
		var list := PackedStringArray()
		for file in files:
			if not _add_path(file, ".wav"):
				return
			list.append(file)
		cues[Cue[key]].files = list
	for key: String in data["stingers"]:
		var phase_name := key.to_upper()
		if not Phase.has(phase_name) or Phase[phase_name] == Phase.UNSET:
			error = "unknown stinger phase: " + key
			return
		var file = data["stingers"][key]
		if not _add_path(file, ".ogg"):
			return
		phases[Phase[phase_name]].stinger = file

func _add_path(file: Variant, extension: String) -> bool:
	if not file is String or file.get_file() != file or not file.ends_with(extension) or file in paths:
		error = "invalid or duplicate bank filename: " + str(file)
		return false
	paths.append(file)
	return true
