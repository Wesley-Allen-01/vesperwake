extends SceneTree
# Dirty-restart check (WCR-005, WCR-060). Launch, record a snapshot, fly a shot, then dirty the run
# (evolve, fight, lock, announce, burn rng, flip the gun) and restart from the pause menu and by returning to
# the title and launching again. The first frame after each restart must match a fresh launch, and so must the first shot.
# Run: scripts/godot --headless --script res://tests/restart/restart_test.gd
# Exits 0 on success and 1 when any check fails.

const DT := 1.0 / 60.0
const SEED := 21037

var failures := 0
var game
var started := false

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: failures += 1

func step(seconds: float) -> void:
	for i in int(seconds / DT):
		tick()

# One frame: the physics step, then the render frame that animates the ship art.
func tick() -> void:
	game.step(DT)
	game._process(DT)

func _initialize() -> void:
	game = load("res://main.tscn").instantiate()
	game.set_physics_process(false)
	root.add_child(game)

func _process(_delta: float) -> bool:
	if started:
		print("FAIL test aborted by a script error")
		quit(1)
		return false
	started = true
	run()
	return false

func art_ev(ship: Node3D) -> float:
	return float(ship.get_meta("vesper_art").get("ev", 0.0))

# Everything a player can see or feel in the first frame of a run.
func snapshot() -> Dictionary:
	var hud: Dictionary = game.hud_data()
	hud.erase("time")
	return {
		"hud": hud, "ev_exterior": art_ev(game.exterior), "ev_cockpit": art_ev(game.cockpit_view),
		"rng": game.rng.state, "barrel": game.barrel, "message": game.message,
		"enemies": game.enemies.size(), "bolts": game.bolts.size(), "wing": game.wing.size(),
		"shard": game.shard == null, "pilot": game.pilot.transform, "fov": game.camera.fov,
		"beacon": game.beacon.visible, "exterior_visible": game.exterior.visible,
		"cockpit_visible": game.cockpit_view.visible,
	}

# Fires one shot and returns which side of the ship it left from.
func first_shot() -> float:
	Input.action_press("fire")
	tick()
	Input.action_release("fire")
	var side := 0.0
	if not game.bolts.is_empty():
		side = signf(game.pilot.to_local(game.bolts[0].node.position).x)
	step(0.5)
	return side

func dirty() -> void:
	game.evolved = true
	game.action_pressed("view")
	step(3.0)
	game.spawn_wave(1)
	game.change_phase(game.ScoreCatalog.Phase.COMBAT)
	game.action_pressed("target")
	Input.action_press("fire")
	step(0.7)
	Input.action_release("fire")
	for i in 7:
		game.rng.randf()
	game.announce("Stale line from the last run.", 5.0)
	game.shake = 1.0
	game.hurt = 1.0
	game.hull = 0.2

func compare(label: String, base: Dictionary, now: Dictionary) -> void:
	for key in base:
		check(base[key] == now[key], "%s: %s matches a fresh launch" % [label, key] + ("" if base[key] == now[key] else "  fresh=%s now=%s" % [base[key], now[key]]))

func run() -> void:
	game.controls.persist = false
	game.autopause = false
	game.choose(0)
	check(game.mode == "flight", "launch reaches flight")
	var fresh := snapshot()
	check(fresh.rng == _seeded_state(), "a fresh launch starts the rng from its seed")
	var fresh_shot := first_shot()
	check(fresh_shot != 0.0, "fresh launch fires a shot")

	dirty()
	check(art_ev(game.exterior) > 0.9 and art_ev(game.cockpit_view) > 0.9, "dirtied run has fully evolved ship art (%s, %s)" % [art_ev(game.exterior), art_ev(game.cockpit_view)])
	check(game.rng.state != _seeded_state() and not game.enemies.is_empty() and not game.bolts.is_empty(), "dirtied run has moved rng, foes and bolts")
	game.back()
	check(game.mode == "paused", "pause")
	game.choose(2)
	check(game.mode == "flight", "Restart mission launches")
	compare("restart", fresh, snapshot())
	check(first_shot() == fresh_shot, "restart: the first shot leaves the same side as a fresh launch")

	dirty()
	game.hull = 0.0
	game.enter_menu()
	check(game.mode == "menu" and game.message == "" and game.message_time == 0.0, "return to title clears the last message")
	game.choose(0)
	compare("title launch", fresh, snapshot())
	check(first_shot() == fresh_shot, "title launch: the first shot leaves the same side as a fresh launch")

	game.free()
	quit(1 if failures > 0 else 0)

func _seeded_state() -> int:
	var probe := RandomNumberGenerator.new()
	probe.seed = SEED
	return probe.state
