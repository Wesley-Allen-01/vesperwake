extends SceneTree
# Headless checks that the smoke pilot is strict: typos fail, each stage owns its style,
# each checkpoint fires once, and a profile's declared outcome is enforced.
# Run: scripts/godot --headless --script res://tests/smoke/pilot_test.gd
# Exits 0 on success and 1 when any check fails.

const Smoke = preload("res://gameplay/smoke.gd")
const DT := 1.0 / 60.0

# Just enough game for the pilot's bookkeeping. Records the exit code the pilot asks for.
class FakeGame extends RefCounted:
	var mission_time := 0.0
	var hull := 1.0
	var kills := 0
	var mode := "flight"
	var phase_time := 0.0
	var enemies := []
	var stats := {"hits": 0, "fired": 0, "exposures": 0}
	var flight := {"shield": 1.0}
	var quit_code := -1
	func quit_game(code := 0) -> void:
		quit_code = code
	func flying() -> bool:
		return true

# Counts the screenshots the pilot actually starts.
class CountingPilot extends Smoke:
	var captures := 0
	func begin_capture(label: String, settle: float) -> void:
		captures += 1
		super(label, settle)

var failures := 0
var game
var started := false

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: failures += 1

func fresh(fake = null) -> Smoke:
	var pilot := Smoke.new()
	pilot.silent = true
	pilot.game = fake if fake != null else FakeGame.new()
	return pilot

func _initialize() -> void:
	game = load("res://main.tscn").instantiate()
	game.set_physics_process(false)
	root.add_child(game)

func _process(_delta: float) -> bool:
	if started:
		# run() is synchronous, so a second frame means it stopped on a script error.
		print("FAIL test aborted by a script error")
		quit(1)
		return false
	started = true
	run()
	return false

func pressed_controls() -> Array:
	var out := []
	for action in Smoke.HELD:
		if Input.is_action_pressed(action): out.append(action)
	return out

func run() -> void:
	profiles()
	stages()
	checkpoints()
	probes()
	styles()
	game.free()
	quit(1 if failures > 0 else 0)

func profiles() -> void:
	check(Smoke.parse_profile("expert") == Smoke.Profile.EXPERT, "expert parses")
	check(Smoke.parse_profile("novice") == Smoke.Profile.NOVICE, "novice parses")
	check(Smoke.parse_profile("lazy") == Smoke.Profile.LAZY, "lazy parses")
	for bad in ["experrt", "", "Expert", "hover"]:
		check(Smoke.parse_profile(bad) == -1, "profile '%s' is rejected" % bad)
	check(Smoke.accepted_profiles() == "expert|novice|lazy", "the accepted names are listed for the error message")

func stages() -> void:
	for each in Smoke.Stage.values():
		check(Smoke.STAGE_STYLE.has(each), "stage %s has a style" % Smoke.Stage.find_key(each))
	var real_styles := Smoke.STAGE_STYLE.values().all(func(each): return Smoke.Style.values().has(each))
	check(real_styles, "every table style is a real Style")
	var pilot := fresh()
	pilot.go(Smoke.Stage.LEG2)
	check(pilot.style == Smoke.Style.NAV, "LEG2 flies to the beacon")
	pilot.go(Smoke.Stage.GATE)
	check(pilot.style == Smoke.Style.RELEASED, "GATE does not inherit the previous style")
	pilot.go(Smoke.Stage.FIGHT)
	check(pilot.style == Smoke.Style.FIGHT and pilot.stage == Smoke.Stage.FIGHT, "FIGHT sets its own style")
	check(pilot.failures == 0, "valid transitions do not fail")
	var broken := fresh()
	broken.go(99 as Smoke.Stage)
	check(broken.failures == 1 and broken.stage == Smoke.Stage.DONE and broken.game.quit_code == 1, "an unknown stage fails immediately and exits 1")
	check(Smoke.stage_budget(Smoke.Stage.IDLE) == 24000, "IDLE keeps its own time budget")
	check(Smoke.stage_budget(Smoke.Stage.FIGHT) == 14000, "FIGHT keeps its own time budget")
	check(Smoke.stage_budget(Smoke.Stage.BOSS) == 22000, "BOSS keeps its own time budget")
	check(Smoke.stage_budget(Smoke.Stage.LEG1) == Smoke.DEFAULT_STAGE_TICKS, "other stages use the default budget")

func checkpoints() -> void:
	var pilot: Smoke = CountingPilot.new()
	pilot.silent = true
	pilot.game = FakeGame.new()
	pilot.capture_dir = "/unused"
	pilot.on_core_opened(null)
	check(pilot.core_open and pilot.gates.exposed and pilot.pending == "exposed" and pilot.captures == 1,
		"first core opening starts exactly one capture")
	pilot.wait = 0
	pilot.on_core_closed(null)
	check(not pilot.core_open, "core close is seen")
	pilot.on_core_opened(null)
	check(pilot.core_open and pilot.captures == 1 and pilot.queued.is_empty(),
		"a second opening starts no capture and queues none")
	pilot.go(Smoke.Stage.REPLAY)
	check(not pilot.gates.exposed and not pilot.core_open, "replay clears the one-shot checkpoints")
	pilot.wait = 0
	pilot.on_core_opened(null)
	check(pilot.captures == 2, "the replay's first opening is captured again")
	pilot = fresh()
	pilot.capture_dir = "/unused"
	pilot.benchmark = true
	pilot.sample("boss")
	pilot.hold("late", 0.5)
	check(pilot.wait == 0 and pilot.queued.size() == 1, "a capture requested during a benchmark window waits for it")

func probes() -> void:
	var cases := [
		[Smoke.Profile.NOVICE, "victory", 0], [Smoke.Profile.NOVICE, "defeat", 1],
		[Smoke.Profile.LAZY, "defeat", 0], [Smoke.Profile.LAZY, "victory", 1],
	]
	for row in cases:
		var fake := FakeGame.new()
		fake.mode = row[1]
		var pilot := fresh(fake)
		pilot.profile = row[0]
		pilot.run_stage()
		check(fake.quit_code == row[2], "%s ending in %s exits %d" % [Smoke.Profile.find_key(row[0]), row[1], row[2]])

func styles() -> void:
	game.controls.persist = false
	game.autopause = false
	game.choose(0)
	for i in 120: game.step(DT)
	var pilot := fresh(game)
	pilot.style = Smoke.Style.RELEASED
	pilot.drive()
	check(pressed_controls().is_empty(), "RELEASED holds nothing")
	pilot.style = Smoke.Style.AWAY
	pilot.drive()
	check(pressed_controls().has("ahead"), "AWAY pushes ahead")
	pilot.style = Smoke.Style.NAV
	pilot.drive()
	check(not pressed_controls().is_empty(), "NAV steers toward the beacon")
	game.spawn_wave(1)
	game.change_phase(game.ScoreCatalog.Phase.COMBAT)
	pilot.profile = Smoke.Profile.LAZY
	pilot.style = Smoke.Style.FIGHT
	pilot.drive()
	check(pressed_controls().has("fire") and game.locked, "FIGHT locks a target and fires")
	pilot.style = Smoke.Style.BOSS
	pilot.drive()
	check(pressed_controls().has("fire"), "BOSS fires")
	pilot.style = 99 as Smoke.Style
	pilot.drive()
	check(pilot.failures == 1 and pressed_controls().is_empty(), "an unknown style is rejected and holds nothing")
	pilot.release()
