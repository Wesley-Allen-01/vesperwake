extends SceneTree
# Headless aiming check against the running game, observed only through public output:
# the HUD's target marks and projected lead marker. It never reads or writes boss or
# enemy internals, so storage refactors leave it alone, and a wrong lead calculation fails it.
# Run: scripts/godot --headless --script res://tests/aim/aim_test.gd
# Exits 0 on success and 1 when any check fails.

const DT := 1.0 / 60.0
const MIN_MOTION_PX := 3.0
const MIN_SAMPLES := 6

var failures := 0
var game
var started := false

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: failures += 1

func step(seconds: float) -> void:
	for i in int(seconds / DT):
		game.step(DT)

func selected_mark() -> Dictionary:
	for mark in game.hud_data().targets:
		if mark.selected: return mark
	return {}

func _initialize() -> void:
	game = load("res://main.tscn").instantiate()
	game.set_physics_process(false)
	root.add_child(game)

# The game finishes building its scene before the first frame, so the checks start there.
func _process(_delta: float) -> bool:
	if started:
		# run() is synchronous, so a second frame means it stopped on a script error.
		print("FAIL test aborted by a script error")
		quit(1)
		return false
	started = true
	run()
	return false

func run() -> void:
	game.controls.persist = false
	game.autopause = false
	game.choose(0)
	check(game.mode == "flight", "launch reaches flight")
	step(2.0)
	game.spawn_wave(1)
	game.change_phase(game.ScoreCatalog.Phase.COMBAT)
	game.action_pressed("target")
	check(game.hud_data().locked, "target lock is on")

	var forward := 0
	var backward := 0
	for round in 24:
		game.flight.velocity = Vector3.ZERO
		var before := selected_mark()
		if before.is_empty(): break
		var lead: Vector2 = game.hud_data().lead
		step(0.25)
		var after := selected_mark()
		if after.is_empty() or not before.on_screen or not after.on_screen: continue
		var moved: Vector2 = after.pos - before.pos
		var offset: Vector2 = lead - before.pos
		if moved.length() < MIN_MOTION_PX or offset.length() < 0.5: continue
		if moved.dot(offset) > 0.0: forward += 1
		else: backward += 1
	print("lead samples: ahead=%d behind=%d" % [forward, backward])
	check(forward + backward >= MIN_SAMPLES, "enough moving-target samples (%d)" % (forward + backward))
	check(backward == 0 and forward > 0, "lead marker sits ahead of the target's motion on every sample")

	# Killing the locked target must release the lock, so the next wave is not auto-locked.
	game.action_pressed("target")
	if not game.hud_data().locked: game.action_pressed("target")
	check(game.hud_data().locked, "lock re-engaged before the wave is cleared")
	for foe in game.enemies.duplicate():
		game.hit(foe, 1000000.0, game.pilot.position)
	check(game.enemies.is_empty(), "wave cleared")
	check(not game.hud_data().locked, "lock releases when the locked target dies")
	game.spawn_wave(2)
	step(0.5)
	check(not game.hud_data().locked, "next wave is not auto-locked")

	game.free()
	quit(1 if failures > 0 else 0)
