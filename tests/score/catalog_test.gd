# Run: scripts/godot --headless --script res://tests/score/catalog_test.gd
extends SceneTree

const Score = preload("res://sound/score.gd")
const Catalog = preload("res://sound/score_catalog.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error("SCORE FAIL: " + detail)

func manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(Catalog.MANIFEST_PATH))

func catalog_error(data: Dictionary) -> String:
	return Catalog.new(data).error

func check_manifest() -> void:
	check(Catalog.new().error.is_empty(), "the committed manifest builds a catalog")
	var data := manifest()
	data["bpm"] = 120.0
	check(is_equal_approx(Catalog.new(data).beat_seconds, 0.5), "the manifest tempo sets the beat length")
	data = manifest()
	data["stems"]["boss_drone"] = "boss_drone_v2.ogg"
	var renamed := Catalog.new(data)
	check(renamed.error.is_empty() and renamed.stems[Catalog.StemId.BOSS_DRONE] == "boss_drone_v2.ogg",
		"a renamed stem file is followed through the manifest")
	data = manifest()
	data["stems"].erase("boss_drone")
	data["stems"]["boss_drone_typo"] = "boss_drone.ogg"
	check("no stem: boss_drone" in catalog_error(data), "a missing stem is named by its key: " + catalog_error(data))
	data = manifest()
	data["stems"]["extra"] = "extra.ogg"
	check("unknown stem: extra" in catalog_error(data), "an unknown stem is named by its key")
	data = manifest()
	data["cues"].erase("kill")
	check("no cue: kill" in catalog_error(data), "a missing cue is named by its key")
	data = manifest()
	data["cues"]["hit"] = []
	check("no variants for cue hit" in catalog_error(data), "a cue without variants is named by its key")
	data = manifest()
	data["stingers"]["unset"] = "unset.ogg"
	check("unknown stinger phase: unset" in catalog_error(data), "a stinger cannot map the UNSET phase")
	data = manifest()
	data["stingers"]["victory"] = "pad.ogg"
	check("duplicate bank filename" in catalog_error(data), "a stinger cannot reuse a stem file")
	check(not Score.stream_problem("pad.ogg", AudioStreamWAV.new()).is_empty(), "a stem must be an Ogg Vorbis stream")
	check(not Score.stream_problem("victory.ogg", AudioStreamWAV.new()).is_empty(), "a stinger must be an Ogg Vorbis stream")
	check(Score.stream_problem("victory.ogg", AudioStreamOggVorbis.new()).is_empty(), "an Ogg Vorbis stinger is accepted")
	check(Score.stream_problem("sfx_ui.wav", AudioStreamWAV.new()).is_empty(), "a WAV cue is accepted")
	check(not Score.stream_problem("sfx_ui.wav", Resource.new()).is_empty(), "a non-audio resource is rejected")

func run() -> void:
	check_manifest()
	var score := Score.new()
	root.add_child(score)
	score.set_phase(Catalog.Phase.MENU)
	score.set_phase(Catalog.Phase.FLIGHT)
	var deadline := Time.get_ticks_msec() + 10000
	while not score.is_ready() and not score.has_failed() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(score.is_ready(), "bank loaded: %s" % score.load_failures())
	check(score.requested_phase == Catalog.Phase.FLIGHT and score.playing_phase == Catalog.Phase.FLIGHT,
		"the most recent phase requested during loading plays first")
	if score.is_ready():
		check_mix(score, [Catalog.StemId.PAD, Catalog.StemId.AIR, Catalog.StemId.BELLS, Catalog.StemId.PULSE])
		score.set_phase(Catalog.Phase.BOSS)
		while score.playing_phase != Catalog.Phase.BOSS and Time.get_ticks_msec() < deadline:
			await process_frame
		check(score.playing_phase == Catalog.Phase.BOSS, "boss phase applied")
		check_mix(score, [Catalog.StemId.AIR, Catalog.StemId.BOSS_DRONE, Catalog.StemId.BOSS_CHOIR, Catalog.StemId.BOSS_DRUMS])
		check(not score.stem_state(Catalog.CLOCK_STEM)["active"], "the boss mix leaves the pad inactive")
		while score.stem_state(Catalog.CLOCK_STEM)["gain_db"] > Score.FADE_FLOOR_DB and Time.get_ticks_msec() < deadline:
			await process_frame
		check(score.stem_state(Catalog.CLOCK_STEM)["gain_db"] == Score.FADE_FLOOR_DB, "the inactive pad faded out")
		await process_frame
		check(score.stem_state(Catalog.CLOCK_STEM)["playing"], "the faded-out pad keeps the transport running")
		score.set_phase(Catalog.Phase.UNSET)
		score.set_phase(999 as Catalog.Phase)
		score.play_fx(999 as Catalog.Cue, Vector3.ZERO)
		check(score.playing_phase == Catalog.Phase.BOSS and score.requested_phase == Catalog.Phase.BOSS,
			"an invalid phase leaves the current phase intact")
	var music_bus := AudioServer.get_bus_index("Music")
	var base_db := AudioServer.get_bus_volume_db(music_bus)
	if score.is_ready():
		score.play_fx(Catalog.Cue.BOSS, Vector3.ZERO)
		await process_frame
		await process_frame
		check(AudioServer.get_bus_volume_db(music_bus) < base_db, "a ducking cue lowers the music bus")
	score.shutdown()
	check(is_equal_approx(AudioServer.get_bus_volume_db(music_bus), base_db), "shutdown restores the music bus volume")
	check(not score.is_ready() and score.stem_state(Catalog.CLOCK_STEM).is_empty(),
		"shutdown clears playback state")
	score.free()
	print("SCORE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func check_mix(score: Score, active: Array[Catalog.StemId]) -> void:
	for stem in score.stem_ids():
		check(score.stem_state(stem)["active"] == active.has(stem),
			"%s in %s has the expected activity" % [Catalog.StemId.find_key(stem), Catalog.Phase.find_key(score.playing_phase)])
