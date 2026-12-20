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

func run() -> void:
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
		check(score.stem_state(Catalog.CLOCK_STEM)["playing"], "the inactive pad keeps the transport running")
		score.set_phase(999 as Catalog.Phase)
		score.play_fx(999 as Catalog.Cue, Vector3.ZERO)
		check(score.playing_phase == Catalog.Phase.BOSS and score.requested_phase == Catalog.Phase.BOSS,
			"an invalid phase leaves the current phase intact")
	score.shutdown()
	check(not score.is_ready() and score.stem_state(Catalog.CLOCK_STEM).is_empty(),
		"shutdown clears playback state")
	score.free()
	print("SCORE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func check_mix(score: Score, active: Array[Catalog.StemId]) -> void:
	for stem in score.stem_ids():
		check(score.stem_state(stem)["active"] == active.has(stem),
			"%s in %s has the expected activity" % [Catalog.StemId.find_key(stem), Catalog.Phase.find_key(score.playing_phase)])
