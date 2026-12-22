extends SceneTree
# Real input routing through the running game (WCR-050 for the flight controls, WCR-022, WCR-051).
# Events go in through Input.parse_input_event, like a device would send them, and the checks look at what
# the pilot sees: ship motion, fired bolts, HUD toggles and labels. Rebinding goes through the pause menu and
# the controls panel. The pilot, which presses actions by name, is checked against the same remaps.
# Controls read and write a temporary config file, never the owner's user://flight.cfg.
# Run: scripts/godot --headless --script res://tests/controls/input_routing_test.gd
# Exits 0 on success and 1 when any check fails.

const Controls = preload("res://gameplay/controls.gd")
const Smoke = preload("res://gameplay/smoke.gd")
const DT := 1.0 / 60.0

var failures := 0
var game
var path := ""
var started := false
var frame_count := 0
var user_file := ProjectSettings.globalize_path("user://flight.cfg")
var user_file_time := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: failures += 1

# ---- real input ------------------------------------------------------------------------------------------------

func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func key(code: int, pressed := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	return e

func mouse(button: int, pressed := true) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	return e

func pad(button: int, pressed := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = pressed
	return e

func stick(axis: int, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e

# Presses and releases a key, a button, or a mouse button: one discrete tap.
func tap(down: InputEvent, up: InputEvent) -> void:
	send(down)
	game.step(DT)
	send(up)

# ---- observations ----------------------------------------------------------------------------------------------

func step(seconds: float) -> void:
	for i in int(seconds / DT):
		game.step(DT)

# Sideways velocity in the ship's own frame after a short burst of held input.
func strafe_after(frames: int) -> float:
	game.flight.velocity = Vector3.ZERO
	for i in frames:
		game.step(DT)
	return game.flight.velocity.dot(game.pilot.basis.x)

func shots_after(frames: int) -> int:
	game.fire_delay = 0.0
	var before: int = game.bolts.size()
	for i in frames:
		game.step(DT)
	return game.bolts.size() - before

func hud(field: String):
	return game.hud_data()[field]

func _caps(entries: Array) -> Array:
	var out := []
	for item in entries:
		out.append_array(item[0])
	return out

# ---- the test --------------------------------------------------------------------------------------------------

func _initialize() -> void:
	path = OS.get_temp_dir().path_join("vesperwake_routing_test_%d.cfg" % OS.get_process_id())
	DirAccess.remove_absolute(path)
	Controls.save_path = path
	user_file_time = FileAccess.get_modified_time(user_file) if FileAccess.file_exists(user_file) else -1
	game = load("res://main.tscn").instantiate()
	game.set_physics_process(false)
	root.add_child(game)

func _process(_delta: float) -> bool:
	frame_count += 1
	if frame_count > 600:
		print("FAIL test did not finish")
		quit(1)
		return false
	if started: return false
	started = true
	run()
	return false

func run() -> void:
	check(Controls.save_path == path and path != user_file, "isolation: the game reads and writes a temporary config")
	game.autopause = false
	game.choose(0)
	check(game.mode == "flight", "launch reaches flight")
	step(3.0)

	held_defaults()
	discrete_defaults()
	remap_through_menu()
	remapped_held()
	pilot_under_remaps()
	remapped_discrete()
	pad_routes()
	persisted_restart()

	DirAccess.remove_absolute(path)
	var now := FileAccess.get_modified_time(user_file) if FileAccess.file_exists(user_file) else -1
	check(now == user_file_time, "isolation: the owner's flight.cfg was not touched")
	quit(1 if failures > 0 else 0)

func held_defaults() -> void:
	check(strafe_after(20) == 0.0 or absf(strafe_after(20)) < 0.05, "held: no input, no strafe")
	send(key(KEY_D))
	var right := strafe_after(20)
	send(key(KEY_D, false))
	send(key(KEY_A))
	var left := strafe_after(20)
	send(key(KEY_A, false))
	check(right > 0.5 and left < -0.5, "held: D strafes right and A left through real key events (%.2f / %.2f)" % [right, left])
	check(shots_after(10) == 0, "held: no bolts without input")
	send(mouse(MOUSE_BUTTON_LEFT))
	check(shots_after(10) > 0, "held: the left mouse button fires")
	send(mouse(MOUSE_BUTTON_LEFT, false))
	step(1.0)

func discrete_defaults() -> void:
	var drift: bool = hud("drift")
	tap(key(KEY_F), key(KEY_F, false))
	check(hud("drift") == not drift, "discrete: F toggles drift")
	tap(key(KEY_F), key(KEY_F, false))
	check(hud("drift") == drift, "discrete: F toggles drift back")
	var cockpit: bool = hud("cockpit")
	tap(key(KEY_V), key(KEY_V, false))
	check(hud("cockpit") == not cockpit, "discrete: V switches the camera")
	tap(key(KEY_V), key(KEY_V, false))
	var power = hud("power")
	tap(key(KEY_R), key(KEY_R, false))
	check(hud("power") != power, "discrete: R cycles power")
	game.spawn_wave(1)
	game.change_phase(game.ScoreCatalog.Phase.COMBAT)
	step(0.5)
	check(not hud("locked"), "discrete: no lock before the key")
	tap(key(KEY_TAB), key(KEY_TAB, false))
	check(hud("locked"), "discrete: Tab locks a target")
	tap(key(KEY_TAB), key(KEY_TAB, false))
	check(not hud("locked"), "discrete: Tab releases the lock")
	# A held key repeating must not retrigger.
	var echo := key(KEY_F)
	send(echo)
	var after_press: bool = hud("drift")
	var repeat := key(KEY_F)
	repeat.echo = true
	send(repeat.duplicate())
	send(repeat.duplicate())
	check(hud("drift") == after_press, "discrete: key echo does not retrigger")
	send(key(KEY_F, false))
	tap(key(KEY_F), key(KEY_F, false))

# Index of the menu row that starts with `prefix`, or -1.
func row_starting(prefix: String) -> int:
	var items: Array = game.menu_items()
	for i in items.size():
		if items[i].begins_with(prefix): return i
	return -1

# Choose Next page until a row starting with `prefix` is on screen. Returns its index.
func goto_row(prefix: String) -> int:
	for i in 5:
		var row := row_starting(prefix)
		if row >= 0: return row
		game.choose(row_starting("Next page"))
	return -1

# Rebind the row labelled `prefix` by choosing it, then sending one real event.
func rebind_row(prefix: String, event: InputEvent) -> void:
	var row := goto_row(prefix)
	check(row >= 0, "menu: %s is listed" % prefix)
	game.choose(row)
	check(game.controls.is_capturing() and game.menu_items()[row] == "Press a key or pad input", "menu: %s waits for input" % prefix)
	send(event)
	check(not game.controls.is_capturing() and game.mode == "options" and game.mapping, "menu: %s captured a real event and the panel stayed open" % prefix)

# Rebind Fire, Strafe R and Drift through the pause menu, the controls panel and real events.
func remap_through_menu() -> void:
	send(key(KEY_ESCAPE))
	check(game.mode == "paused", "menu: Esc pauses")
	game.choose(1)
	check(game.mode == "options", "menu: Settings opens")
	game.choose(0)
	check(game.mapping, "menu: Controls opens the bindings panel")
	var pages := []
	var starts := []
	for i in 5:
		var items: Array = game.menu_items()
		var next := row_starting("Next page")
		pages.append(items[next])
		starts.append(items[0].split("   ")[0])
		check(items.size() == next + 3 and items[next + 1] == "Defaults" and items[next + 2] == "Back", "menu: page %d ends Next page, Defaults, Back" % (i + 1))
		game.choose(next)
	check(pages == ["Next page   1 / 4", "Next page   2 / 4", "Next page   3 / 4", "Next page   4 / 4", "Next page   1 / 4"],
		"menu: Next page cycles 1/4 to 4/4 and wraps (%s)" % [pages])
	check(starts == ["Thrust", "Descend", "Pitch up", "Drift", "Thrust"], "menu: the pages start where the table puts them (%s)" % [starts])
	rebind_row("Strafe R", key(KEY_L))
	rebind_row("Drift", key(KEY_K))
	rebind_row("Fire", key(KEY_J))
	check(game.menu_items()[row_starting("Fire")].begins_with("Fire   J"), "menu: Fire now shows J")
	# Back out and resume.
	game.choose(row_starting("Back"))
	check(not game.mapping and game.mode == "options", "menu: Back leaves the bindings panel")
	game.choose(game.menu_items().size() - 1)
	check(game.mode == "paused", "menu: Back returns to the pause menu")
	game.choose(0)
	check(game.flying(), "menu: Resume returns to flight")
	var keys: Dictionary = game.hud_data().hints.keys
	check(keys["fire"] == "J" and keys["right"] == "L" and keys["drift"] == "K", "hints: the HUD labels follow the remaps")

func remapped_held() -> void:
	send(key(KEY_L))
	var right := strafe_after(20)
	send(key(KEY_L, false))
	send(key(KEY_D))
	var old := strafe_after(20)
	send(key(KEY_D, false))
	check(right > 0.5, "remapped held: L now strafes right (%.2f)" % right)
	check(absf(old) < 0.05, "remapped held: the old D key does nothing (%.2f)" % old)
	send(key(KEY_J))
	check(shots_after(10) > 0, "remapped held: J fires")
	send(key(KEY_J, false))
	step(1.0)
	send(mouse(MOUSE_BUTTON_LEFT))
	var old_fire := shots_after(10)
	send(mouse(MOUSE_BUTTON_LEFT, false))
	check(old_fire == 0, "remapped held: the old left mouse button no longer fires")
	step(1.0)
	# The scripted pilot presses actions by name, so it follows whatever they are bound to.
	Input.action_press("fire")
	check(shots_after(10) > 0, "pilot: pressing the Fire action fires, whatever it is bound to")
	Input.action_release("fire")
	step(1.0)

func remapped_discrete() -> void:
	var drift: bool = hud("drift")
	tap(key(KEY_K), key(KEY_K, false))
	check(hud("drift") == not drift, "remapped discrete: K toggles drift")
	tap(key(KEY_K), key(KEY_K, false))
	tap(key(KEY_F), key(KEY_F, false))
	check(hud("drift") == drift, "remapped discrete: the old F key does nothing")
	var before: bool = hud("drift")
	game.action_pressed("drift")
	check(hud("drift") == not before, "pilot: the drift action works when the pilot calls it by name")
	game.action_pressed("drift")

func pad_routes() -> void:
	var power = hud("power")
	tap(pad(JOY_BUTTON_Y), pad(JOY_BUTTON_Y, false))
	check(hud("power") != power, "pad: Y cycles power")
	send(stick(JOY_AXIS_LEFT_X, 1.0))
	var right := strafe_after(20)
	send(stick(JOY_AXIS_LEFT_X, 0.0))
	check(right > 0.5, "pad: left stick right strafes right (%.2f)" % right)
	send(stick(JOY_AXIS_LEFT_X, -1.0))
	var left := strafe_after(20)
	send(stick(JOY_AXIS_LEFT_X, 0.0))
	check(left < -0.5, "pad: left stick left strafes left (%.2f)" % left)
	send(stick(JOY_AXIS_TRIGGER_RIGHT, 1.0))
	check(shots_after(10) > 0, "pad: the right trigger fires")
	send(stick(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	step(1.0)
	# Rebind Fire's pad binding to a stick direction through the panel.
	send(key(KEY_ESCAPE))
	game.choose(1)
	game.choose(0)
	var fire_row := goto_row("Fire")
	game.choose(fire_row)
	send(stick(JOY_AXIS_RIGHT_Y, 0.5))
	check(game.controls.is_capturing(), "pad: a half stick push does not bind")
	send(stick(JOY_AXIS_RIGHT_Y, -0.95))
	check(not game.controls.is_capturing(), "pad: a full stick push binds")
	check(game.menu_items()[fire_row].ends_with("RS Y−"), "pad: Fire's row shows RS Y− (%s)" % game.menu_items()[fire_row])
	send(stick(JOY_AXIS_RIGHT_Y, 0.0))
	game.choose(row_starting("Back"))
	game.choose(game.menu_items().size() - 1)
	game.choose(0)
	send(stick(JOY_AXIS_RIGHT_Y, -1.0))
	var stick_fire := shots_after(10)
	send(stick(JOY_AXIS_RIGHT_Y, 0.0))
	check(stick_fire > 0, "pad: Fire on the right stick fires")
	check(_caps(game.pad_keys()).has("RS Y"), "hints: the controller card shows the new stick binding")
	step(1.0)

# A fresh game reads the saved file and gets the same bindings.
func persisted_restart() -> void:
	var map_before := {}
	for id in ["fire", "right", "drift", "boost", "dodge"]:
		var events := []
		for event in InputMap.action_get_events(id):
			events.append(event.as_text())
		events.sort()
		map_before[id] = events
	var rows_before: Array = game.controls.rows()
	var restored = Controls.new()
	restored.page = game.controls.page
	var map_after := {}
	for id in map_before:
		var events := []
		for event in InputMap.action_get_events(id):
			events.append(event.as_text())
		events.sort()
		map_after[id] = events
	check(map_after == map_before, "restart: a fresh Controls restores InputMap from the file")
	check(restored.rows() == rows_before, "restart: it restores the same labels")
	restored.reset_controls()
	restored.page = 0
	var defaults: Array = restored.rows()
	check(defaults[3].begins_with("Strafe R   D"), "restart: Defaults restores Strafe R to D (%s)" % defaults[3])
	var again = Controls.new()
	again.page = 0
	check(again.rows() == defaults, "restart: Defaults was saved")

func friendly_bolts() -> int:
	return game.bolts.filter(func(bolt): return not bolt.hostile).size()

# The real smoke pilot, not a hand-pressed action: its own fight code presses its Fire action, which must
# follow the remap (Fire is on J here and the left mouse button no longer fires).
func pilot_under_remaps() -> void:
	game.spawn_wave(1)
	game.change_phase(game.ScoreCatalog.Phase.COMBAT)
	step(0.5)
	var pilot := Smoke.new()
	pilot.silent = true
	pilot.game = game
	pilot.profile = Smoke.Profile.LAZY
	pilot.style = Smoke.Style.FIGHT
	game.fire_delay = 0.0
	var before := friendly_bolts()
	for i in 30:
		pilot.drive()
		game.step(DT)
	var held: bool = Input.is_action_pressed(Controls.FIRE)
	pilot.release()
	check(held and friendly_bolts() > before, "pilot: the smoke pilot's fight code fires the remapped Fire action (%d new bolts)" % (friendly_bolts() - before))
	check(not Input.is_action_pressed(Controls.FIRE), "pilot: releasing lets go of Fire")
	check(hud("locked"), "pilot: the pilot locked a target")
	step(1.0)
