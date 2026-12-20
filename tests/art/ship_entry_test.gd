extends SceneTree
## Ship factory failures through the game's real entry points: startup, launch and spawn_wave.
## A rejected ship (the factory returns null) must stop the transition before anything is attached
## or committed: no null dereference, no half-built scene, no leaked ship. A mid-mission failure
## returns to the title, which is a clean state.
## Run: scripts/godot --headless --script res://tests/art/ship_entry_test.gd

const Models = preload("res://art/models.gd")

# The real factory, except that chosen kinds fail after `allow` successes.
class FailingModels extends "res://art/models.gd":
	var failing_kinds := {}
	var allow := 0
	var built: Array[Node3D] = []

	# Ships this factory made that are neither freed nor in the scene: they were dropped.
	func dropped() -> int:
		var n := 0
		for ship in built:
			if is_instance_valid(ship) and not ship.is_inside_tree():
				n += 1
		return n

	func make_ship(kind: ShipKind) -> Node3D:
		if failing_kinds.has(kind):
			if allow <= 0:
				push_error("test: forced factory failure for %s" % str(kind))
				return null
			allow -= 1
		var ship := super(kind)
		built.append(ship)
		return ship

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func failing(kind: Models.ShipKind, allow := 0) -> FailingModels:
	var m := FailingModels.new()
	m.failing_kinds[kind] = true
	m.allow = allow
	return m


func new_game(models = null) -> Node:
	var game = load("res://main.tscn").instantiate()
	game.set_physics_process(false)
	if models != null:
		game.models = models
	return game


var started := false


func _process(_delta: float) -> bool:
	if started:
		print("FAIL test aborted by a script error")
		quit(1)
		return false
	started = true
	run()
	return false


func run() -> void:
	# Startup: a ship the factory rejects stops the game before it builds any of the scene.
	for kind in [Models.ShipKind.PLAYER, Models.ShipKind.COCKPIT]:
		var factory := failing(kind)
		var game := new_game(factory)
		root.add_child(game)
		var name := str(Models.ShipKind.find_key(kind)).to_lower()
		check(game.get_child_count() == 0, "startup with a rejected %s attaches nothing" % name)
		check(game.exterior == null and game.cockpit_view == null, "startup with a rejected %s keeps no ship" % name)
		root.remove_child(game)
		game.free()
		check(factory.dropped() == 0, "startup with a rejected %s leaks no ship" % name)

	# Launch: the wingmen are built before anything changes, so a failure leaves the title as it was.
	for allowed in [0, 1]:
		var game := new_game()
		root.add_child(game)
		game.controls.persist = false
		var factory := failing(Models.ShipKind.PLAYER, allowed)
		game.models = factory
		var children := game.get_child_count()
		game.launch()
		check(game.mode == "menu" and game.phase == "menu", "launch with wingman %d rejected stays on the title" % (allowed + 1))
		check(game.wing.is_empty() and game.get_child_count() == children, "launch with wingman %d rejected attaches no ship" % (allowed + 1))
		check(factory.dropped() == 0 and not factory.built.is_empty() == (allowed > 0), "launch with wingman %d rejected leaks no ship" % (allowed + 1))
		game.models = Models.new()
		game.launch()
		check(game.mode == "flight" and game.wing.size() == 2, "the same game launches once the factory works")
		root.remove_child(game)
		game.free()

	# spawn_wave: every ship of the wave is built before the wave, the phase or the message change.
	for case in [[Models.ShipKind.ENEMY, 1, 1], [Models.ShipKind.ENEMY, 1, 2], [Models.ShipKind.BOSS, 3, 0]]:
		var kind: Models.ShipKind = case[0]
		var number: int = case[1]
		var allowed: int = case[2]
		var game := new_game()
		root.add_child(game)
		game.controls.persist = false
		game.autopause = false
		game.launch()
		var factory := failing(kind, allowed)
		game.models = factory
		var label := "%s wave %d after %d built" % [str(Models.ShipKind.find_key(kind)).to_lower(), number, allowed]
		game.spawn_wave(number)
		check(game.enemies.is_empty(), "rejected " + label + " leaves no enemy")
		check(game.phase != "boss" and game.wave != number, "rejected " + label + " commits no wave or phase")
		check(game.mode == "menu", "rejected " + label + " returns to the title")
		check(factory.dropped() == 0 and factory.built.size() == allowed, "rejected " + label + " leaks no ship")
		root.remove_child(game)
		game.free()

	# A wave scheduled during flight is built inside step(): on a rejection the title's reset state
	# must survive the rest of that same step.
	var later := new_game()
	root.add_child(later)
	later.controls.persist = false
	later.autopause = false
	later.launch()
	later.step(1.0 / 60.0)
	later.models = failing(Models.ShipKind.ENEMY)
	later.wave = 1
	later.next_wave = 0.001
	later.step(1.0 / 60.0)
	check(later.mode == "menu" and later.enemies.is_empty() and later.wave == 0, "a rejected scheduled wave returns to the title")
	check(later.ally_delay == 1.0, "the rest of the step does not touch the reset squad (ally_delay %s)" % str(later.ally_delay))
	check(later.next_wave < 0.0 and later.mission_time == 0.0, "the reset mission clock and wave timer stay reset")
	root.remove_child(later)
	later.free()

	print("PASS ship entry" if failures == 0 else "FAIL ship entry: %d" % failures)
	quit(1 if failures > 0 else 0)
