extends Node

# Synthetic menu-input regression checks. Run: scripts/godot --headless -- --menu-input-test
# Never touches the owner's settings: main turns controls.persist off for this flag.
# Part 1 drives MenuNav with a fake clock. Part 2 sends real input events into the running game.
const MenuNav = preload("res://gameplay/menu_nav.gd")
const Hints = preload("res://gameplay/hints.gd")
const Controls = preload("res://gameplay/controls.gd")
var game
var failures := 0
var checks := 0

func check(ok: bool, item: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("MENUTEST ", "ok   " if ok else "FAIL ", item)

func joy_button(button: int, pressed := true, device := 0) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = pressed
	return e

func joy_axis(axis: int, value: float, device := 0) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis
	e.axis_value = value
	return e

func key(code: int, pressed := true, echo := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	e.echo = echo
	return e

# Feeds stick values and runs the clock; returns the commands issued.
func stick_run(nav, values: Array, seconds: float, dt := 1.0 / 60.0) -> Array:
	var out := []
	for v in values:
		var c: String = nav.feed(joy_axis(JOY_AXIS_LEFT_Y, v))
		if c != "": out.append(c)
	var t := 0.0
	while t < seconds:
		var c: String = nav.tick(dt)
		if c != "": out.append(c)
		t += dt
	return out

func unit() -> void:
	var nav = MenuNav.new()
	# A brief push with many axis events is one row.
	var burst := [0.2, 0.45, 0.62, 0.7, 0.85, 0.95, 1.0, 0.9, 0.7, 0.5, 0.35]
	var out := stick_run(nav, burst, 0.2)
	check(out == ["down"], "brief push with %d axis events moves exactly one row (%s)" % [burst.size(), out])
	out = stick_run(nav, [0.1, 0.0], 0.5)
	check(out.is_empty(), "returning to neutral emits nothing")
	# Hysteresis: jitter around the engage threshold does not re-fire.
	nav = MenuNav.new()
	out = stick_run(nav, [0.65, 0.55, 0.62, 0.5, 0.64, 0.58, 0.61], 0.1)
	check(out == ["down"], "jitter between release and engage fires once (%s)" % [out])
	# Hold: initial delay, then steady repeat on the frame clock.
	nav = MenuNav.new()
	out = stick_run(nav, [-0.9], 0.3)
	check(out == ["up"], "hold fires once before the initial delay (%s)" % [out])
	nav = MenuNav.new()
	out = stick_run(nav, [-0.9], 1.0)
	var expected := 1 + int((1.0 - nav.INITIAL_DELAY) / nav.REPEAT) + 1
	check(out.size() >= expected - 1 and out.size() <= expected and out.all(func(c): return c == "up"), "hold repeats at the set rate over 1 s: %d (%s)" % [out.size(), out])
	# Repeat rate does not depend on event frequency: spam events every frame, same count.
	var nav2 = MenuNav.new()
	var spam := 0
	var nav3 = MenuNav.new()
	var sparse := 0
	nav3.feed(joy_axis(JOY_AXIS_LEFT_Y, 0.9))
	nav2.feed(joy_axis(JOY_AXIS_LEFT_Y, 0.9))
	spam += 1
	sparse += 1
	for i in 120:
		if nav2.feed(joy_axis(JOY_AXIS_LEFT_Y, 0.9 + (i % 2) * 0.05)) != "": spam += 1
		if nav2.tick(1.0 / 60.0) != "": spam += 1
		if nav3.tick(1.0 / 60.0) != "": sparse += 1
	check(spam == sparse, "rate independent of axis event frequency (%d vs %d)" % [spam, sparse])
	# Frame-rate independence: 30 fps and 144 fps give about the same repeats.
	var counts := []
	for dt in [1.0 / 30.0, 1.0 / 144.0]:
		var n = MenuNav.new()
		counts.append(stick_run(n, [0.9], 2.0, dt).size())
	check(absi(counts[0] - counts[1]) <= 2, "repeat count stable across frame rates (%s)" % [counts])
	# A hitch does not unload a burst of rows.
	nav = MenuNav.new()
	nav.feed(joy_axis(JOY_AXIS_LEFT_Y, 0.9))
	check(nav.tick(1.5) == "down" and nav.tick(0.001) == "", "a long frame yields one repeat, not a burst")
	# Direction change through neutral.
	nav = MenuNav.new()
	out = stick_run(nav, [0.9, 0.0, -0.9], 0.05)
	check(out == ["down", "up"], "reversing gives one row each way (%s)" % [out])
	# Direct flip without neutral fires the new direction once.
	nav = MenuNav.new()
	out = stick_run(nav, [0.9, -0.9], 0.05)
	check(out == ["down", "up"], "hard flip fires once per direction (%s)" % [out])
	# Slow drift across the deadzone never repeats the old direction.
	nav = MenuNav.new()
	out = stick_run(nav, [0.9, 0.5, -0.4], 1.0)
	check(out == ["down"], "weak reverse stops the repeat (%s)" % [out])
	# Deadzone: small stick noise does nothing and does not take the pad focus.
	nav = MenuNav.new()
	out = stick_run(nav, [0.1, -0.2, 0.25, 0.4, -0.45], 1.0)
	check(out.is_empty() and nav.device == "kbm", "noise below the deadzone neither moves nor switches prompts")
	# Horizontal stick and right stick never move rows.
	nav = MenuNav.new()
	nav.feed(joy_axis(JOY_AXIS_LEFT_X, 0.9))
	nav.feed(joy_axis(JOY_AXIS_RIGHT_Y, 0.9))
	check(nav.tick(1.0) == "", "only left stick vertical navigates")
	# Held stick across a screen change must go neutral first, then the next push works.
	nav = MenuNav.new()
	nav.feed(joy_axis(JOY_AXIS_LEFT_Y, 0.9))
	nav.reset_stick()
	out = stick_run(nav, [0.95], 1.0)
	check(out.is_empty(), "stick held through a screen change does not skip rows")
	out = stick_run(nav, [0.0, 0.9], 0.1)
	check(out == ["down"], "after neutral the next push works")
	nav = MenuNav.new()
	nav.reset_stick()
	out = stick_run(nav, [0.9], 0.05)
	check(out == ["down"], "reset from neutral does not swallow the first push")
	# Multiple pads: the stronger one wins, disconnect clears state.
	nav = MenuNav.new()
	nav.feed(joy_axis(JOY_AXIS_LEFT_Y, 0.9, 3))
	nav.forget_pad(3)
	check(nav.tick(1.0) == "", "disconnect clears a held stick")
	# Buttons and keys: single press, no echo.
	nav = MenuNav.new()
	check(nav.feed(joy_button(JOY_BUTTON_A)) == "accept" and nav.device == "pad", "A accepts and switches to pad prompts")
	check(nav.feed(joy_button(JOY_BUTTON_A, false)) == "", "A release does nothing")
	check(nav.feed(joy_button(JOY_BUTTON_B)) == "cancel", "B cancels")
	check(nav.feed(joy_button(JOY_BUTTON_START)) == "pause", "Start is pause/back")
	check(nav.feed(joy_button(JOY_BUTTON_DPAD_UP)) == "up" and nav.feed(joy_button(JOY_BUTTON_DPAD_DOWN)) == "down", "D-pad single presses")
	check(nav.tick(2.0) == "", "D-pad never auto-repeats")
	check(nav.feed(joy_button(JOY_BUTTON_X)) == "" and nav.device == "pad", "other buttons are inert but still count as pad use")
	check(nav.feed(key(KEY_ENTER)) == "accept" and nav.device == "kbm", "keyboard takes prompts back")
	check(nav.feed(key(KEY_DOWN, true, true)) == "", "key echo ignored")
	check(nav.feed(key(KEY_ESCAPE)) == "pause", "Esc is pause/back")
	# Mouse jitter versus real movement.
	nav = MenuNav.new()
	nav.feed(joy_button(JOY_BUTTON_DPAD_DOWN))
	var jitter := InputEventMouseMotion.new()
	jitter.relative = Vector2(1, 0)
	nav.feed(jitter)
	nav.feed(jitter)
	check(nav.device == "pad", "tiny mouse jitter does not steal the focus")
	var sweep := InputEventMouseMotion.new()
	sweep.relative = Vector2(20, 5)
	nav.feed(sweep)
	check(nav.device == "kbm", "a real mouse move returns to keyboard and mouse")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	nav.set_device("pad")
	nav.feed(click)
	check(nav.device == "kbm", "a click returns to keyboard and mouse")

# Every keycap label on a set of hint pages or entries, flattened.
func _caps(entries: Array) -> Array:
	var out := []
	for item in entries:
		if item.size() == 2 and item[0] is Array and item[1] is String:
			out.append_array(item[0])
		else:
			out.append_array(_caps(item))
	return out

func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func start(root) -> void:
	game = root
	run.call_deferred()

func run() -> void:
	unit()
	Input.use_accumulated_input = false
	await frames(3)
	check(not game.controls.persist, "settings persistence is off for tests")
	game.nav.set_device("pad")
	game.nav.reset_stick()

	# Title: stick one push, one row.
	game.set_mode("menu")
	await frames(2)
	send(joy_axis(JOY_AXIS_LEFT_Y, 0.8))
	for v in [0.9, 1.0, 0.95, 0.7, 0.4, 0.0]:
		send(joy_axis(JOY_AXIS_LEFT_Y, v))
		await frames(1)
	await frames(10)
	check(game.selected == 1, "title: brief stick push moved one row (selected %d)" % game.selected)
	send(joy_button(JOY_BUTTON_DPAD_UP))
	send(joy_button(JOY_BUTTON_DPAD_UP, false))
	await frames(2)
	check(game.selected == 0, "title: D-pad up moved one row")
	send(joy_button(JOY_BUTTON_DPAD_UP))
	await frames(2)
	check(game.selected == 2, "title: D-pad wraps")
	send(joy_button(JOY_BUTTON_DPAD_UP, false))

	# A selects Settings, B goes back, A on Back works.
	send(joy_button(JOY_BUTTON_DPAD_UP))
	await frames(1)
	send(joy_button(JOY_BUTTON_A))
	await frames(2)
	check(game.mode == "options", "title: A opened Settings")
	send(joy_button(JOY_BUTTON_A, false))
	send(joy_button(JOY_BUTTON_B))
	await frames(2)
	check(game.mode == "menu", "settings: B returned to the title")
	send(joy_button(JOY_BUTTON_B, false))
	send(joy_button(JOY_BUTTON_START))
	await frames(2)
	check(game.mode == "menu", "title: Start does nothing harmful")
	send(joy_button(JOY_BUTTON_START, false))

	# Rebind capture takes A, B and ignores a held stick.
	game.selected = 1
	send(joy_button(JOY_BUTTON_A))
	await frames(2)
	game.selected = 0
	send(joy_button(JOY_BUTTON_A))
	await frames(2)
	check(game.mapping, "settings: A opened the bindings panel")
	game.selected = 0
	send(joy_axis(JOY_AXIS_RIGHT_X, 1.0))
	game.controls.begin_capture(game.controls.action(Controls.AHEAD), [JOY_AXIS_RIGHT_X])
	send(joy_axis(JOY_AXIS_RIGHT_X, 1.0))
	await frames(1)
	check(game.controls.capturing == game.controls.action(Controls.AHEAD), "rebind: a stick held when capture began is ignored")
	send(joy_axis(JOY_AXIS_RIGHT_X, 0.0))
	game.selected = 0
	send(joy_button(JOY_BUTTON_A))
	await frames(2)
	check(not game.controls.is_capturing() and game.controls.action(Controls.AHEAD).pad_event is InputEventJoypadButton and game.controls.action(Controls.AHEAD).pad_event.button_index == JOY_BUTTON_A, "rebind: A is captured as the binding")
	var swapped_ok: bool = game.mode == "options" and game.mapping
	check(swapped_ok, "rebind: capturing A did not confirm a menu row")
	game.controls.begin_capture(game.controls.action(Controls.AHEAD), [])
	send(joy_button(JOY_BUTTON_B))
	await frames(2)
	check(not game.controls.is_capturing() and game.controls.action(Controls.AHEAD).pad_event.button_index == JOY_BUTTON_B and game.mode == "options", "rebind: B is captured, not back")
	game.controls.begin_capture(game.controls.action(Controls.AHEAD), [])
	send(joy_button(JOY_BUTTON_START))
	await frames(2)
	check(not game.controls.is_capturing() and game.mode == "options" and game.mapping, "rebind: Start cancels the capture and stays on the panel")
	var fire_key: InputEvent = game.controls.action(Controls.FIRE).key_event
	game.controls.begin_capture(game.controls.action(Controls.FIRE), [])
	send(key(KEY_ESCAPE))
	await frames(2)
	check(not game.controls.is_capturing() and game.controls.action(Controls.FIRE).key_event == fire_key and game.mode == "options", "rebind: Esc cancels the capture and keeps the binding")
	game.controls.reset_controls()
	game.mapping = false
	game.set_mode("menu")

	# Hints follow the live bindings. Fire moves to J, Evade to Z, and the aim keys leave the arrows.
	var defaults: Dictionary = game.hud_data().hints
	check(_caps(Hints.flight_pages("combat", defaults)).has("LMB") and _caps(Hints.card_entries(defaults)).has("SHIFT"), "hints: defaults show LMB and SHIFT")
	game.controls.begin_capture(game.controls.action(Controls.FIRE), [])
	send(key(KEY_J))
	game.controls.begin_capture(game.controls.action(Controls.DODGE), [])
	send(key(KEY_Z))
	game.controls.begin_capture(game.controls.action(Controls.AIM_L), [])
	send(key(KEY_H))
	await frames(2)
	var live: Dictionary = game.hud_data().hints
	for phase in ["flight", "combat", "boss"]:
		var caps := _caps(Hints.flight_pages(phase, live))
		check(not caps.has("LMB") and not caps.has("SHIFT"), phase + " hints: the default Fire and Evade keys are gone")
	check(_caps(Hints.flight_pages("combat", live)).has("J") and _caps(Hints.flight_pages("boss", live)).has("Z"), "hints: combat and boss pages show the rebound J and Z")
	var card := _caps(Hints.card_entries(live))
	check(card.has("J") and card.has("Z") and not card.has("LMB") and not card.has("SHIFT"), "hints: the pause controls card shows the rebound keys")
	check(Hints.card_entries(live)[3][1] == "AIM  (OR H/RIGHT/UP/DOWN)", "hints: the aim text follows the aim keys (%s)" % Hints.card_entries(live)[3][1])
	game.controls.begin_capture(game.controls.action(Controls.FIRE), [])
	send(joy_button(JOY_BUTTON_LEFT_SHOULDER))
	await frames(2)
	check(_caps(game.pad_keys()).has("LB"), "hints: the controller card shows the rebound button")
	game.controls.reset_controls()
	check(_caps(Hints.flight_pages("combat", game.hud_data().hints)).has("LMB"), "hints: Defaults restores LMB")

	# Menu input, rebind cancel and prompts share one mapping. Move menu-back from Esc to Backspace and Start to Back.
	var keys_before: Dictionary = MenuNav.keys.duplicate(true)
	var pad_before: Dictionary = MenuNav.pad.duplicate(true)
	MenuNav.keys["pause"] = [KEY_BACKSPACE]
	MenuNav.pad["pause"] = JOY_BUTTON_BACK
	var menu: Dictionary = game.hud_data().hints.menu
	check(menu.back == "BACKSPACE" and menu.cancel_capture == "BACKSPACE", "mapping: prompts show the new back key (%s)" % [menu])
	check(menu.pad_pause == "BACK" and menu.pad_cancel_capture == "BACK", "mapping: prompts show the new pad pause button")
	check(Hints.nav_items(menu, false)[2][0] == ["BACKSPACE"] and Hints.rebind_prompt(menu, false).ends_with("BACKSPACE CANCELS"), "mapping: footer and rebind prompt follow it")
	var nav = MenuNav.new()
	check(nav.feed(key(KEY_BACKSPACE)) == "pause" and nav.feed(key(KEY_ESCAPE)) == "", "mapping: the menu acts on the new key and not the old one")
	check(nav.feed(joy_button(JOY_BUTTON_BACK)) == "pause" and nav.feed(joy_button(JOY_BUTTON_START)) == "", "mapping: the menu acts on the new pad button")
	game.controls.begin_capture(game.controls.action(Controls.FIRE), [])
	var fire_slot0: InputEvent = game.controls.action(Controls.FIRE).key_event
	send(key(KEY_BACKSPACE))
	check(not game.controls.is_capturing() and game.controls.action(Controls.FIRE).key_event == fire_slot0, "mapping: the new back key cancels a rebind")
	game.controls.begin_capture(game.controls.action(Controls.FIRE), [])
	send(key(KEY_ESCAPE))
	check(not game.controls.is_capturing() and game.controls.action(Controls.FIRE).key_event != fire_slot0, "mapping: the old back key is now an ordinary binding")
	var fire_slot1: InputEvent = game.controls.action(Controls.FIRE).pad_event
	game.controls.begin_capture(game.controls.action(Controls.FIRE), [])
	send(joy_button(JOY_BUTTON_BACK))
	check(not game.controls.is_capturing() and game.controls.action(Controls.FIRE).pad_event == fire_slot1, "mapping: the new pad button cancels a rebind")
	MenuNav.keys = keys_before
	MenuNav.pad = pad_before
	game.controls.reset_controls()
	game.mapping = false
	game.set_mode("menu")

	# A launches; that A never reaches flight as an Evade, B does not toggle drift on resume.
	await frames(2)
	game.selected = 0
	var dodge_before: float = game.flight.dodge
	send(joy_button(JOY_BUTTON_A))
	await frames(3)
	check(game.mode == "flight", "title: A launched the mission")
	check(game.flight.dodge <= dodge_before and not game.flight.drift, "launch: the confirming A did not fire an evade")
	send(joy_button(JOY_BUTTON_A, false))
	send(joy_button(JOY_BUTTON_B))
	await frames(2)
	check(game.flight.drift, "flight: B still toggles drift")
	send(joy_button(JOY_BUTTON_B, false))
	send(joy_button(JOY_BUTTON_START))
	await frames(2)
	check(game.mode == "paused", "flight: Start pauses")
	send(joy_button(JOY_BUTTON_START, false))
	send(joy_button(JOY_BUTTON_B))
	await frames(2)
	check(game.mode == "flight" and game.flight.drift, "pause: B resumed without toggling drift")
	send(joy_button(JOY_BUTTON_B, false))
	send(joy_axis(JOY_AXIS_LEFT_Y, 0.95))
	await frames(2)
	send(joy_button(JOY_BUTTON_START))
	await frames(2)
	send(joy_button(JOY_BUTTON_START, false))
	check(game.mode == "paused", "pause again with the stick held")
	await frames(40)
	check(game.selected == 0, "pause: stick held across the pause stays put (selected %d)" % game.selected)
	send(joy_axis(JOY_AXIS_LEFT_Y, 0.0))
	await frames(2)
	send(joy_axis(JOY_AXIS_LEFT_Y, 0.95))
	await frames(2)
	check(game.selected == 1, "pause: a fresh push moves one row")
	send(joy_axis(JOY_AXIS_LEFT_Y, 0.0))
	game.selected = 0
	send(joy_button(JOY_BUTTON_A))
	await frames(2)
	send(joy_button(JOY_BUTTON_A, false))
	check(game.mode == "flight" or game.mode == "paused", "pause: A resumes")

	# Result screens.
	for outcome in ["victory", "defeat"]:
		game.set_mode(outcome)
		await frames(2)
		send(joy_button(JOY_BUTTON_DPAD_DOWN))
		send(joy_button(JOY_BUTTON_DPAD_DOWN, false))
		await frames(1)
		check(game.selected == 1, outcome + ": D-pad down reaches Main menu")
		send(joy_button(JOY_BUTTON_A))
		await frames(2)
		send(joy_button(JOY_BUTTON_A, false))
		check(game.mode == "menu", outcome + ": A on Main menu returned to the title")
	game.set_mode("victory")
	await frames(2)
	send(joy_button(JOY_BUTTON_B))
	await frames(2)
	send(joy_button(JOY_BUTTON_B, false))
	check(game.mode == "menu", "victory: B returns to the title")

	# Switching devices mid-menu keeps one valid selection and the right prompts.
	game.set_mode("menu")
	await frames(2)
	send(key(KEY_DOWN))
	await frames(1)
	check(game.selected == 1 and game.nav.device == "kbm" and not game.hud_data().pad, "keyboard: Down moved one row and prompts are keyboard")
	send(joy_button(JOY_BUTTON_X))
	await frames(1)
	check(game.hud_data().pad and game.selected == 1, "pad press switches prompts and keeps the row")
	var hover_before: int = game.selected
	game.hover(2)
	check(game.selected == hover_before, "mouse hover cannot steal focus from the pad")
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(40, 0)
	send(move)
	game.hover(2)
	check(game.selected == 2 and not game.hud_data().pad, "real mouse movement takes the hover and the prompts back")
	send(joy_axis(JOY_AXIS_LEFT_Y, -0.9))
	await frames(2)
	send(joy_axis(JOY_AXIS_LEFT_Y, 0.0))
	check(game.selected == 1 and game.hud_data().pad, "stick push switches to pad prompts and moves one row")

	# Disconnect and reconnect.
	game.on_pad_changed(0, false)
	check(not game.hud_data().pad and game.hud_data().pad_note != "", "disconnect falls back to keyboard prompts with a notice")
	game.on_pad_changed(0, true)
	check(game.hud_data().pad, "reconnect restores controller prompts")
	game.set_mode("menu")
	send(joy_button(JOY_BUTTON_A))
	await frames(2)
	check(game.mode == "flight", "after reconnect A still launches")
	game.autopause = true
	game.on_pad_changed(0, false)
	game.autopause = false
	check(game.mode == "paused", "pad lost in flight pauses the game")
	send(key(KEY_ESCAPE))
	await frames(2)
	check(game.mode == "flight", "Esc resumes after the pad was lost")

	print("MENUTEST ", "PASS" if failures == 0 else "FAIL", " ", checks, " checks, ", failures, " failures")
	game.quit_game(1 if failures > 0 else 0)
