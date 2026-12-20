extends SceneTree
# Binding capture, conflicts, labels and persistence (WCR-051, WCR-082), observed through InputMap, the
# saved config file and the labels the player sees. It never reads the owner's user://flight.cfg: every
# Controls instance here points at a temporary file.
# Run: scripts/godot --headless --script res://tests/controls/controls_test.gd
# Exits 0 on success and 1 when any check fails.

const Controls = preload("res://gameplay/controls.gd")
const LEGACY := "res://tests/controls/fixtures/legacy_flight.cfg"

var failures := 0
var path := ""

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: failures += 1

# ---- event factories -------------------------------------------------------------------------------------------

func key(code: int, pressed := true, echo := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	e.echo = echo
	return e

func mouse(button: int, pressed := true) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	return e

func button(index: int, pressed := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = pressed
	return e

func axis(index: int, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = index
	e.axis_value = value
	return e

# ---- probes: what the game and the player observe --------------------------------------------------------------

# Rebinding helpers. Actions are looked up by ID, never by row.
func key_event(controls, id: String) -> InputEvent:
	return controls.event_of(id, Controls.Slot.KEY)

func pad_event(controls, id: String) -> InputEvent:
	return controls.event_of(id, Controls.Slot.PAD)

func begin(controls, id: String, held := []) -> void:
	controls.begin_capture(id, held)

func rebind(controls, id: String, event: InputEvent) -> bool:
	begin(controls, id)
	return controls.capture(event)

# A short, comparable description of an InputMap event, independent of the controls module.
func describe(event: InputEvent) -> String:
	if event is InputEventKey: return "key:%d" % event.physical_keycode
	if event is InputEventMouseButton: return "mouse:%d" % event.button_index
	if event is InputEventJoypadButton: return "pad:%d" % event.button_index
	if event is InputEventJoypadMotion: return "axis:%d%s" % [event.axis, "+" if event.axis_value > 0.0 else "-"]
	return "?"

func map_of(id: String) -> Array:
	var out := []
	for event in InputMap.action_get_events(id):
		out.append(describe(event))
	out.sort()
	return out

func snapshot() -> Dictionary:
	var out := {}
	for id in DEFAULTS:
		out[id] = map_of(id)
	return out

func fresh(file := path) -> Object:
	Controls.save_path = file
	return Controls.new()

func reset_file() -> void:
	DirAccess.remove_absolute(path)

# ---- the independent oracle: the pre-refactor default bindings, written out by hand ----------------------------

const DEFAULTS := {
	"ahead": ["key:%d" % KEY_W, "axis:1-"], "back": ["key:%d" % KEY_S, "axis:1+"],
	"left": ["key:%d" % KEY_A, "axis:0-"], "right": ["key:%d" % KEY_D, "axis:0+"],
	"up": ["key:%d" % KEY_SPACE, "pad:%d" % JOY_BUTTON_DPAD_UP], "down": ["key:%d" % KEY_C, "pad:%d" % JOY_BUTTON_DPAD_DOWN],
	"roll_l": ["key:%d" % KEY_Q, "pad:%d" % JOY_BUTTON_LEFT_SHOULDER], "roll_r": ["key:%d" % KEY_E, "pad:%d" % JOY_BUTTON_RIGHT_SHOULDER],
	"aim_l": ["key:%d" % KEY_LEFT, "axis:2-"], "aim_r": ["key:%d" % KEY_RIGHT, "axis:2+"],
	"aim_u": ["key:%d" % KEY_UP, "axis:3-"], "aim_d": ["key:%d" % KEY_DOWN, "axis:3+"],
	"fire": ["mouse:%d" % MOUSE_BUTTON_LEFT, "axis:5+"], "boost": ["mouse:%d" % MOUSE_BUTTON_RIGHT, "axis:4+"],
	"dodge": ["key:%d" % KEY_SHIFT, "pad:%d" % JOY_BUTTON_A], "drift": ["key:%d" % KEY_F, "pad:%d" % JOY_BUTTON_B],
	"view": ["key:%d" % KEY_V, "pad:%d" % JOY_BUTTON_X], "power": ["key:%d" % KEY_R, "pad:%d" % JOY_BUTTON_Y],
	"target": ["key:%d" % KEY_TAB, "pad:%d" % JOY_BUTTON_RIGHT_STICK],
}
# The order the player sees on the controls pages, and that the pause card and flight hints are built in.
const ORDER := ["ahead", "back", "left", "right", "up", "down", "roll_l", "roll_r", "aim_l", "aim_r", "aim_u", "aim_d",
	"fire", "boost", "dodge", "drift", "view", "power", "target"]

func expect_default_map(what: String, boost_fallback := true) -> void:
	var ok := true
	for id in DEFAULTS:
		var want: Array = DEFAULTS[id].duplicate()
		if id == "boost" and boost_fallback:
			want.append("key:%d" % KEY_B)
		want.sort()
		if map_of(id) != want:
			ok = false
			print("     ", id, " has ", map_of(id), " wanted ", want)
	check(ok, what)

# ---- checks ----------------------------------------------------------------------------------------------------

func _initialize() -> void:
	path = OS.get_temp_dir().path_join("vesperwake_controls_test_%d.cfg" % OS.get_process_id())
	reset_file()
	check(path != ProjectSettings.globalize_path("user://flight.cfg"), "test config is not the owner's flight.cfg")
	defaults_and_order()
	labels()
	capture_keys_and_mouse()
	capture_pad()
	capture_axes()
	axis_threshold()
	cancel_and_ignored()
	swaps()
	boost_fallback()
	persistence()
	legacy_file()
	reset_file()
	unknown_axis_label()
	shuffled_table()
	invalid_saved_entries()
	malformed_payloads()
	float_threshold()
	encapsulation()
	config_slot_keys()
	mutable_aliases()
	unphysical_payloads()
	saved_devices()
	physical_key_table()
	quit(1 if failures > 0 else 0)

func defaults_and_order() -> void:
	var controls = fresh()
	expect_default_map("defaults: InputMap holds the original keyboard, mouse, button, stick and trigger bindings")
	var ids := []
	for id in controls.ids():
		ids.append(str(id))
	check(ids == ORDER, "defaults: actions keep the original menu order")
	var rows: Array = controls.rows()
	check(rows.size() == 8 and rows[0] == "Thrust   W / LS Y−" and rows[1] == "Reverse   S / LS Y+", "defaults: first page shows Thrust and Reverse with their labels (%s)" % [rows.slice(0, 2)])
	check(rows[5] == "Next page   1 / 4" and rows[6] == "Defaults" and rows[7] == "Back", "defaults: page footer is Next page 1 / 4, Defaults, Back")
	var labels := []
	for page in 4:
		controls.page = page
		for text in controls.rows().slice(0, 5 if page < 3 else 4):
			labels.append(text.split("   ")[0])
	check(labels == ["Thrust", "Reverse", "Strafe L", "Strafe R", "Ascend", "Descend", "Roll L", "Roll R", "Turn L", "Turn R",
		"Pitch up", "Pitch down", "Fire", "Boost", "Evade", "Drift", "Camera", "Power", "Lock"], "defaults: pages list every action in order with its label (%s)" % [labels])

func labels() -> void:
	var controls = fresh()
	var want := {
		"A": button(JOY_BUTTON_A), "B": button(JOY_BUTTON_B), "X": button(JOY_BUTTON_X), "Y": button(JOY_BUTTON_Y),
		"Back": button(JOY_BUTTON_BACK), "Guide": button(JOY_BUTTON_GUIDE), "Start": button(JOY_BUTTON_START),
		"LS": button(JOY_BUTTON_LEFT_STICK), "RS": button(JOY_BUTTON_RIGHT_STICK), "LB": button(JOY_BUTTON_LEFT_SHOULDER),
		"RB": button(JOY_BUTTON_RIGHT_SHOULDER), "Up": button(JOY_BUTTON_DPAD_UP), "Down": button(JOY_BUTTON_DPAD_DOWN),
		"Left": button(JOY_BUTTON_DPAD_LEFT), "Right": button(JOY_BUTTON_DPAD_RIGHT), "Share": button(JOY_BUTTON_MISC1),
		"P1": button(JOY_BUTTON_PADDLE1), "P2": button(JOY_BUTTON_PADDLE2), "P3": button(JOY_BUTTON_PADDLE3),
		"P4": button(JOY_BUTTON_PADDLE4), "Touch": button(JOY_BUTTON_TOUCHPAD),
		"LS X+": axis(JOY_AXIS_LEFT_X, 1.0), "LS X−": axis(JOY_AXIS_LEFT_X, -1.0),
		"LS Y+": axis(JOY_AXIS_LEFT_Y, 1.0), "LS Y−": axis(JOY_AXIS_LEFT_Y, -1.0),
		"RS X+": axis(JOY_AXIS_RIGHT_X, 1.0), "RS X−": axis(JOY_AXIS_RIGHT_X, -1.0),
		"RS Y+": axis(JOY_AXIS_RIGHT_Y, 1.0), "RS Y−": axis(JOY_AXIS_RIGHT_Y, -1.0),
		"LT": axis(JOY_AXIS_TRIGGER_LEFT, 1.0), "RT": axis(JOY_AXIS_TRIGGER_RIGHT, 1.0),
		"LMB": mouse(MOUSE_BUTTON_LEFT), "RMB": mouse(MOUSE_BUTTON_RIGHT), "MMB": mouse(MOUSE_BUTTON_MIDDLE),
		"Mouse 4": mouse(MOUSE_BUTTON_WHEEL_UP),
	}
	var bad := []
	for text in want:
		var got: String = controls.label_for(want[text])
		if got != text: bad.append("%s != %s" % [got, text])
	check(bad.is_empty(), "labels: every pad button, stick direction, trigger and mouse button reads correctly %s" % [bad])
	check(controls.label_for(button(JOY_BUTTON_SDL_MAX + 40)) != "", "labels: an unknown pad button gets a fallback label")
	check(Controls.pad_label(JOY_BUTTON_START) == "Start" and Controls.pad_label(99) == "Pad 99", "labels: pad_label names buttons and falls back")
	check(controls.label_for(key(KEY_J)) == "J", "labels: a key reads as its name")

func capture_keys_and_mouse() -> void:
	var controls = fresh()
	check(rebind(controls, "fire", key(KEY_J)), "capture: a key press is captured")
	check(map_of("fire") == ["axis:5+", "key:%d" % KEY_J], "capture: Fire moved from the mouse button to J in InputMap (%s)" % [map_of("fire")])
	check(controls.label_for(key_event(controls, "fire")) == "J", "capture: the controls row now shows J")
	check(not controls.is_capturing(), "capture: capture mode ends after a binding")
	var written := ConfigFile.new()
	written.load(path)
	var stored = written.get_value("fire", "0", null)
	check(stored is InputEventKey and stored.physical_keycode == KEY_J, "capture: the binding is saved as soon as it is captured")
	check(rebind(controls, "dodge", mouse(MOUSE_BUTTON_MIDDLE)), "capture: a mouse button is captured")
	check(map_of("dodge") == ["mouse:%d" % MOUSE_BUTTON_MIDDLE, "pad:%d" % JOY_BUTTON_A], "capture: Evade moved to the middle mouse button")
	check(controls.label_for(key_event(controls, "dodge")) == "MMB", "capture: the mouse binding is labelled MMB")
	# Modifiers and the key's character do not leak into the binding: it is the physical key only.
	var shifted := key(KEY_J)
	shifted.shift_pressed = true
	shifted.keycode = KEY_K
	rebind(controls, "view", shifted)
	check(map_of("view") == ["key:%d" % KEY_J, "pad:%d" % JOY_BUTTON_X], "capture: a key is bound by its physical code, not its modifiers (%s)" % [map_of("view")])
	reset_file()

func capture_pad() -> void:
	var controls = fresh()
	check(rebind(controls, "power", button(JOY_BUTTON_RIGHT_STICK)), "capture: a controller button is captured")
	check(map_of("power") == ["key:%d" % KEY_R, "pad:%d" % JOY_BUTTON_RIGHT_STICK], "capture: Power's controller binding moved, its key stayed")
	check(map_of("target") == ["key:%d" % KEY_TAB, "pad:%d" % JOY_BUTTON_Y], "capture: the displaced Lock took Power's old button (%s)" % [map_of("target")])
	check(rebind(controls, "dodge", button(JOY_BUTTON_START)) == true and not controls.is_capturing(), "capture: Start cancels instead of binding")
	check(map_of("dodge") == ["key:%d" % KEY_SHIFT, "pad:%d" % JOY_BUTTON_A], "capture: the cancelled row kept its binding")
	reset_file()

func capture_axes() -> void:
	var controls = fresh()
	begin(controls, "ahead", [])
	check(not controls.capture(axis(JOY_AXIS_RIGHT_X, 0.79)) and controls.is_capturing(), "axis: a 0.79 deflection is ignored")
	check(not controls.capture(axis(JOY_AXIS_RIGHT_X, -0.79)) and controls.is_capturing(), "axis: a -0.79 deflection is ignored")
	check(not controls.capture(axis(JOY_AXIS_RIGHT_X, 0.0)) and controls.is_capturing(), "axis: a neutral stick is ignored")
	check(controls.capture(axis(JOY_AXIS_RIGHT_X, 0.9)), "axis: a larger push is captured")
	check(map_of("ahead") == ["axis:2+", "key:%d" % KEY_W], "axis: the positive direction is kept (%s)" % [map_of("ahead")])
	check(controls.label_for(pad_event(controls, "ahead")) == "RS X+", "axis: the row shows RS X+")
	check(map_of("aim_r") == ["axis:1-", "key:%d" % KEY_RIGHT], "axis: aim_r, which owned RS X+, took Thrust's old stick direction (%s)" % [map_of("aim_r")])
	begin(controls, "back", [])
	check(controls.capture(axis(JOY_AXIS_LEFT_X, -1.0)), "axis: full negative deflection is captured")
	check(map_of("back") == ["axis:0-", "key:%d" % KEY_S], "axis: the negative direction is kept (%s)" % [map_of("back")])
	check(controls.label_for(pad_event(controls, "back")) == "LS X−", "axis: the row shows LS X−")
	rebind(controls, "drift", axis(JOY_AXIS_TRIGGER_LEFT, 1.0))
	check(map_of("drift") == ["axis:4+", "key:%d" % KEY_F] and controls.label_for(pad_event(controls, "drift")) == "LT", "axis: a trigger is captured and labelled LT")
	check(map_of("boost").has("pad:%d" % JOY_BUTTON_B), "axis: the displaced Boost took Drift's old button (%s)" % [map_of("boost")])
	# A stick held when capture starts cannot become the binding until it returns to neutral.
	begin(controls, "view", [JOY_AXIS_RIGHT_Y])
	check(not controls.capture(axis(JOY_AXIS_RIGHT_Y, 1.0)) and controls.is_capturing(), "axis: a stick held at the start is ignored")
	check(not controls.capture(axis(JOY_AXIS_RIGHT_Y, 0.2)) and controls.is_capturing(), "axis: returning to neutral does not bind")
	check(controls.capture(axis(JOY_AXIS_RIGHT_Y, 1.0)), "axis: the same stick binds after it has been neutral")
	check(map_of("view").has("axis:3+"), "axis: the released stick direction is bound to Camera")
	reset_file()

# The threshold is 0.8 exactly. A float32 event value of 0.8 is a hair above the double 0.8, so a naive
# comparison binds it. These two fail on the original module.
func axis_threshold() -> void:
	var controls = fresh()
	begin(controls, "ahead", [])
	check(not controls.capture(axis(JOY_AXIS_RIGHT_X, 0.8)) and controls.is_capturing(), "axis threshold: exactly 0.8 is ignored")
	controls.cancel_capture()
	begin(controls, "ahead", [])
	check(not controls.capture(axis(JOY_AXIS_RIGHT_X, -0.8)) and controls.is_capturing(), "axis threshold: exactly -0.8 is ignored")
	reset_file()

func cancel_and_ignored() -> void:
	var controls = fresh()
	var before := snapshot()
	begin(controls, "fire", [])
	check(controls.capture(key(KEY_ESCAPE)) and not controls.is_capturing(), "cancel: Esc ends capture")
	begin(controls, "fire", [])
	check(controls.capture(button(JOY_BUTTON_START)) and not controls.is_capturing(), "cancel: Start ends capture")
	check(snapshot() == before, "cancel: nothing changed in InputMap")
	check(not FileAccess.file_exists(path), "cancel: nothing was saved")
	begin(controls, "fire", [])
	var ignored := [key(KEY_J, false), key(KEY_J, true, true), mouse(MOUSE_BUTTON_LEFT, false), button(JOY_BUTTON_A, false),
		InputEventMouseMotion.new(), InputEventScreenTouch.new()]
	var all_ignored := true
	for event in ignored:
		if controls.capture(event) or not controls.is_capturing(): all_ignored = false
	check(all_ignored, "ignored: releases, key echo, motion and unrelated events leave capture waiting")
	check(snapshot() == before, "ignored: InputMap is untouched")
	reset_file()

func swaps() -> void:
	var controls = fresh()
	rebind(controls, "drift", key(KEY_W))
	check(map_of("drift").has("key:%d" % KEY_W) and map_of("ahead").has("key:%d" % KEY_F) and not map_of("ahead").has("key:%d" % KEY_W),
		"swap: claiming Thrust's key hands Thrust the old Drift key (%s / %s)" % [map_of("drift"), map_of("ahead")])
	rebind(controls, "dodge", button(JOY_BUTTON_B))
	check(map_of("dodge").has("pad:%d" % JOY_BUTTON_B) and map_of("drift").has("pad:%d" % JOY_BUTTON_A), "swap: controller buttons swap too")
	rebind(controls, "fire", mouse(MOUSE_BUTTON_RIGHT))
	check(map_of("fire").has("mouse:%d" % MOUSE_BUTTON_RIGHT) and map_of("boost").has("mouse:%d" % MOUSE_BUTTON_LEFT), "swap: mouse buttons swap")
	var seen := {}
	var unique := true
	for id in DEFAULTS:
		for text in map_of(id):
			if text == "key:%d" % KEY_B: continue
			var slot := "%s|%s" % [text.begins_with("key") or text.begins_with("mouse"), text]
			if seen.has(slot): unique = false
			seen[slot] = id
	check(unique, "swap: after the swaps no input is bound to two actions")
	reset_file()

func boost_fallback() -> void:
	var controls = fresh()
	expect_default_map("fallback: B boosts by default")
	rebind(controls, "drift", key(KEY_B))
	var boost := map_of("boost")
	check(not boost.has("key:%d" % KEY_B), "fallback: binding B to Drift removes it from Boost (%s)" % [boost])
	check(map_of("drift") == ["key:%d" % KEY_B, "pad:%d" % JOY_BUTTON_B], "fallback: Drift owns B alone (%s)" % [map_of("drift")])
	rebind(controls, "drift", key(KEY_F))
	check(map_of("boost").has("key:%d" % KEY_B), "fallback: moving B away brings the Boost fallback back")
	rebind(controls, "boost", key(KEY_B))
	var b_events := 0
	for event in InputMap.action_get_events("boost"):
		if event is InputEventKey and event.physical_keycode == KEY_B: b_events += 1
	check(b_events == 1, "fallback: Boost bound to B holds one B, not two (%d)" % b_events)
	# Changing an unrelated binding must not re-add the fallback while another action owns B.
	rebind(controls, "drift", key(KEY_B))
	rebind(controls, "view", key(KEY_N))
	var count := 0
	for id in DEFAULTS:
		for event in InputMap.action_get_events(id):
			if event is InputEventKey and event.physical_keycode == KEY_B: count += 1
	check(count == 1, "fallback: B stays on exactly one action after an unrelated rebind (%d)" % count)
	controls.reset_controls()
	expect_default_map("fallback: Defaults restores B on Boost")
	reset_file()

func persistence() -> void:
	reset_file()
	var controls = fresh()
	check(not FileAccess.file_exists(path), "persist: a fresh instance does not write a file by itself")
	rebind(controls, "fire", key(KEY_J))
	rebind(controls, "ahead", axis(JOY_AXIS_RIGHT_X, -0.95))
	rebind(controls, "drift", key(KEY_B))
	rebind(controls, "power", mouse(MOUSE_BUTTON_MIDDLE))
	controls.settings.sensitivity = 1.75
	controls.settings.flashes = false
	controls.save()
	var map_before := snapshot()
	var rows_before: Array = controls.rows()
	var other = fresh()
	check(snapshot() == map_before, "persist: a new instance restores InputMap exactly")
	check(other.rows() == rows_before, "persist: a new instance restores the labels")
	check(other.settings.sensitivity == 1.75 and other.settings.flashes == false and other.settings.blur == true, "persist: settings round-trip")
	check(not map_of("boost").has("key:%d" % KEY_B), "persist: the boost fallback is still off when B is bound elsewhere")
	other.reset_controls()
	expect_default_map("persist: Defaults restores every binding")
	var third = fresh()
	expect_default_map("persist: Defaults was saved, so the next start is back to the defaults")
	check(third.settings.sensitivity == 1.75, "persist: Defaults keeps the aim and comfort settings")
	reset_file()
	# An unreadable file falls back to the defaults.
	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_string("this is not a config [[[")
	broken.close()
	fresh()
	expect_default_map("persist: a corrupt file falls back to the defaults")
	reset_file()

# A file written by the original controls module (tests/controls/fixtures/legacy_flight.cfg) must keep working.
# It remaps Fire to J, Boost to B, Drift's pad to LB (swapping Roll L's to B), Thrust's pad to RS Y-
# (swapping Pitch up's to LS Y-) and Strafe L's pad to LT (swapping Boost's to LS X-), with blur off and 150% aim.
func legacy_file() -> void:
	var controls = fresh(LEGACY)
	var want := DEFAULTS.duplicate(true)
	want["fire"][0] = "key:%d" % KEY_J
	want["boost"] = ["key:%d" % KEY_B, "axis:0-"]
	want["drift"][1] = "pad:%d" % JOY_BUTTON_LEFT_SHOULDER
	want["roll_l"][1] = "pad:%d" % JOY_BUTTON_B
	want["ahead"][1] = "axis:3-"
	want["aim_u"][1] = "axis:1-"
	want["left"][1] = "axis:4+"
	var ok := true
	for id in want:
		var expected: Array = want[id].duplicate()
		expected.sort()
		if map_of(id) != expected:
			ok = false
			print("     ", id, " has ", map_of(id), " wanted ", expected)
	check(ok, "legacy: the original flight.cfg loads into InputMap")
	check(map_of("boost").count("key:%d" % KEY_B) == 1, "legacy: Boost bound to B holds one B")
	check(controls.settings.blur == false and controls.settings.sensitivity == 1.5 and controls.settings.shake and controls.settings.flashes, "legacy: settings load")
	check(controls.label_for(key_event(controls, "fire")) == "J" and controls.label_for(pad_event(controls, "left")) == "LT", "legacy: labels follow the loaded bindings")
	# Saving writes the same layout: one section per action ID with keys "0" and "1", plus [settings].
	var out := OS.get_temp_dir().path_join("vesperwake_controls_legacy_%d.cfg" % OS.get_process_id())
	Controls.save_path = out
	controls.save()
	var original := ConfigFile.new()
	original.load(LEGACY)
	var written := ConfigFile.new()
	written.load(out)
	check(written.get_sections() == original.get_sections(), "legacy: saving keeps the section names")
	var same := true
	for section in original.get_sections():
		if original.get_section_keys(section) != written.get_section_keys(section): same = false
		for k in original.get_section_keys(section):
			var a = original.get_value(section, k)
			var b = written.get_value(section, k)
			if a is InputEvent:
				if not (b is InputEvent) or describe(a) != describe(b): same = false
			elif a != b:
				same = false
	check(same, "legacy: saving keeps every section, key, setting, and each binding's kind, code and direction")
	DirAccess.remove_absolute(out)
	# A file with only some sections fills the rest from the defaults.
	var partial := ConfigFile.new()
	partial.set_value("fire", "0", key(KEY_J))
	partial.save(path)
	fresh()
	check(map_of("fire") == ["axis:5+", "key:%d" % KEY_J] and map_of("dodge") == ["key:%d" % KEY_SHIFT, "pad:%d" % JOY_BUTTON_A], "legacy: a partial file keeps its entries and defaults the rest")

# An axis outside the four sticks and two triggers indexes past the original module's label array.
func unknown_axis_label() -> void:
	var controls = fresh()
	check(controls.label_for(axis(JOY_AXIS_SDL_MAX, 1.0)) != "" and controls.label_for(axis(JOY_AXIS_SDL_MAX, -1.0)) != "", "labels: an unknown axis gets a fallback label")

# Row order is presentation only. With the table reversed, defaults, the B fallback, rebinding, Defaults and a
# saved original flight.cfg all behave the same.
func shuffled_table() -> void:
	reset_file()
	Controls.save_path = path
	var table := Controls.default_actions()
	table.reverse()
	var controls = Controls.new(table)
	expect_default_map("shuffled: defaults and the boost fallback do not depend on row order")
	check(controls.ids()[0] == &"target" and controls.rows()[0].begins_with("Lock"), "shuffled: the menu follows the table order")
	rebind(controls, "drift", key(KEY_B))
	check(not map_of("boost").has("key:%d" % KEY_B) and map_of("drift").has("key:%d" % KEY_B), "shuffled: B moves off Boost when another action claims it")
	rebind(controls, "left", axis(JOY_AXIS_RIGHT_X, 0.9))
	check(map_of("left").has("axis:2+") and map_of("aim_r").has("axis:0-"), "shuffled: axis rebinding and swaps hold (%s / %s)" % [map_of("left"), map_of("aim_r")])
	controls.reset_controls()
	expect_default_map("shuffled: Defaults restores everything")
	reset_file()
	var shuffled_legacy := Controls.default_actions()
	shuffled_legacy.reverse()
	Controls.save_path = LEGACY
	var loaded = Controls.new(shuffled_legacy)
	check(map_of("fire") == ["axis:5+", "key:%d" % KEY_J] and map_of("ahead").has("axis:3-") and map_of("left").has("axis:4+"),
		"shuffled: the original flight.cfg loads by action ID, not row (%s)" % [map_of("fire")])
	check(map_of("boost").count("key:%d" % KEY_B) == 1, "shuffled: the legacy Boost on B has no duplicate")
	loaded.persist = false

# Saved entries of the wrong kind or an unusable key fall back to the defaults instead of binding nonsense.
func invalid_saved_entries() -> void:
	reset_file()
	var bad := ConfigFile.new()
	bad.set_value("fire", "0", button(JOY_BUTTON_A))      # a controller button in the keyboard column
	bad.set_value("fire", "1", key(KEY_J))                # a key in the controller column
	bad.set_value("ahead", "0", "W")                      # not an event at all
	bad.set_value("dodge", "0", InputEventKey.new())      # a key event with no key
	bad.set_value("drift", "0", key(KEY_K))               # one valid entry among them
	bad.save(path)
	fresh()
	check(map_of("fire") == ["axis:5+", "mouse:%d" % MOUSE_BUTTON_LEFT], "invalid saved: wrong-kind entries use the defaults (%s)" % [map_of("fire")])
	check(map_of("ahead") == ["axis:1-", "key:%d" % KEY_W], "invalid saved: a non-event entry uses the default")
	check(map_of("dodge") == ["key:%d" % KEY_SHIFT, "pad:%d" % JOY_BUTTON_A], "invalid saved: a keyless key event uses the default")
	check(map_of("drift") == ["key:%d" % KEY_K, "pad:%d" % JOY_BUTTON_B], "invalid saved: valid entries still load")
	reset_file()

# ---- review round 1 --------------------------------------------------------------------------------------------

func with_saved(id: String, slot: int, event: Variant) -> Object:
	reset_file()
	var cfg := ConfigFile.new()
	cfg.set_value(id, str(slot), event)
	cfg.save(path)
	return fresh()

# Events with an impossible payload must neither load over a working default nor be captured.
func malformed_payloads() -> void:
	var zero_mouse := InputEventMouseButton.new()           # button index 0 is MOUSE_BUTTON_NONE
	var far_mouse := InputEventMouseButton.new()
	far_mouse.button_index = 99
	var no_key := InputEventKey.new()
	var no_button := InputEventJoypadButton.new()
	no_button.button_index = JOY_BUTTON_INVALID
	var no_axis := axis(JOY_AXIS_INVALID, 1.0)
	var flat_trigger := axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	var half_stick := axis(JOY_AXIS_LEFT_X, 0.5)
	var bad_key_slot := {"zero mouse button": zero_mouse, "mouse button 99": far_mouse, "keyless key": no_key}
	var bad_pad_slot := {"invalid pad button": no_button, "invalid axis": no_axis, "trigger at 0.0": flat_trigger, "stick at 0.5": half_stick}
	for name in bad_key_slot:
		var c = with_saved("drift", 0, bad_key_slot[name])
		check(map_of("drift") == ["key:%d" % KEY_F, "pad:%d" % JOY_BUTTON_B], "malformed load: %s keeps the default (%s)" % [name, map_of("drift")])
	for name in bad_pad_slot:
		var c = with_saved("drift", 1, bad_pad_slot[name])
		check(map_of("drift") == ["key:%d" % KEY_F, "pad:%d" % JOY_BUTTON_B], "malformed load: %s keeps the default (%s)" % [name, map_of("drift")])
	var controls = fresh()
	for name in {"zero mouse button": zero_mouse, "mouse button 99": far_mouse, "invalid pad button": no_button, "invalid axis": no_axis}:
		var event: InputEvent = {"zero mouse button": zero_mouse, "mouse button 99": far_mouse, "invalid pad button": no_button, "invalid axis": no_axis}[name]
		event = event.duplicate()
		event.set("pressed", true) if not (event is InputEventJoypadMotion) else null
		begin(controls, "drift")
		check(not controls.capture(event) and controls.is_capturing(), "malformed capture: %s is ignored" % name)
		controls.cancel_capture()
	check(map_of("drift") == ["key:%d" % KEY_F, "pad:%d" % JOY_BUTTON_B], "malformed capture: nothing was bound")
	# Legitimate bindings with no special label still load and keep a readable fallback.
	var odd_mouse := InputEventMouseButton.new()
	odd_mouse.button_index = MOUSE_BUTTON_XBUTTON1
	var c1 = with_saved("drift", 0, odd_mouse)
	check(map_of("drift").has("mouse:%d" % MOUSE_BUTTON_XBUTTON1) and c1.label_for(odd_mouse) == "Mouse 8", "legit load: an extra mouse button loads and is labelled Mouse 8")
	var odd_button := button(99)
	var c2 = with_saved("drift", 1, odd_button)
	check(map_of("drift").has("pad:99") and c2.label_for(odd_button) == "Pad 99", "legit load: an unlisted pad button loads and is labelled Pad 99")
	var odd_axis := axis(JOY_AXIS_SDL_MAX, -1.0)
	var c3 = with_saved("drift", 1, odd_axis)
	check(map_of("drift").has("axis:%d-" % JOY_AXIS_SDL_MAX) and c3.label_for(odd_axis) == "Axis %d−" % JOY_AXIS_SDL_MAX, "legit load: an unlisted axis loads and is labelled Axis 6−")
	reset_file()

# The nearest 32-bit float above `value`, the next magnitude an input device can report.
func next_float(value: float) -> float:
	var bytes := PackedByteArray()
	bytes.resize(4)
	bytes.encode_float(0, value)
	bytes.encode_u32(0, bytes.decode_u32(0) + 1)
	return bytes.decode_float(0)

func float_threshold() -> void:
	var up := next_float(0.8)
	check(up > 0.8 and up < 0.80001, "float: the next 32-bit value above 0.8 is %.9f" % up)
	for sign in [1.0, -1.0]:
		var controls = fresh()
		begin(controls, "ahead")
		check(not controls.capture(axis(JOY_AXIS_RIGHT_X, 0.8 * sign)) and controls.is_capturing(), "float: exactly %s0.8 is ignored" % ("" if sign > 0 else "-"))
		check(controls.capture(axis(JOY_AXIS_RIGHT_X, up * sign)), "float: the next representable magnitude %s%.9f binds" % ["" if sign > 0 else "-", up])
		check(map_of("ahead").has("axis:2%s" % ("+" if sign > 0 else "-")), "float: its sign is kept")
		reset_file()
	var controls = fresh()
	begin(controls, "ahead")
	check(controls.capture(axis(JOY_AXIS_RIGHT_X, 0.80000048875809)), "float: 0.80000048875809 binds")
	reset_file()

# Consumers get queries and snapshots, never the live records.
func encapsulation() -> void:
	var controls = fresh()
	check(not controls.has_method("action") and controls.get("actions") == null and controls.get("capturing") == null, "encapsulation: no public action records or collection")
	check(controls.has_method("event_of"), "encapsulation: bindings are read as snapshots")
	if controls.has_method("event_of"):
		var before := snapshot()
		var rows_before: Array = controls.rows()
		var fire_key: InputEvent = controls.event_of(&"fire", Controls.Slot.KEY)
		fire_key.button_index = MOUSE_BUTTON_MIDDLE
		var fire_pad: InputEvent = controls.event_of(&"fire", Controls.Slot.PAD)
		fire_pad.axis = JOY_AXIS_LEFT_X
		check(snapshot() == before and controls.rows() == rows_before, "encapsulation: editing a returned snapshot changes neither InputMap nor the labels")
		check(controls.event_of(&"fire", Controls.Slot.KEY).button_index == MOUSE_BUTTON_LEFT, "encapsulation: the stored binding is unaffected by the snapshot edit")
		var live: InputEvent = InputMap.action_get_events("fire")[0]
		live.set("button_index", MOUSE_BUTTON_MIDDLE) if live is InputEventMouseButton else null
		check(controls.event_of(&"fire", Controls.Slot.KEY).button_index == MOUSE_BUTTON_LEFT, "encapsulation: editing InputMap's event does not alter the stored binding")
	reset_file()

func config_slot_keys() -> void:
	var controls = fresh()
	controls.save()
	var cfg := ConfigFile.new()
	cfg.load(path)
	var ok := true
	for id in DEFAULTS:
		ok = ok and cfg.get_section_keys(id) == PackedStringArray(["0", "1"])
		var first = cfg.get_value(id, "0")
		var second = cfg.get_value(id, "1")
		ok = ok and (first is InputEventKey or first is InputEventMouseButton) and (second is InputEventJoypadButton or second is InputEventJoypadMotion)
	check(ok, "config: every action is saved with keyboard/mouse under \"0\" and controller under \"1\"")
	reset_file()

# ---- review round 2 --------------------------------------------------------------------------------------------

# Nothing handed in or out may be a live alias of what the bindings, InputMap and the config are built from.
func mutable_aliases() -> void:
	var controls = fresh()
	check(controls.get("saved") == null and controls.get("settings_file") == null, "alias: the config object is not public")
	# A table the caller keeps editing after construction cannot change the defaults.
	var table := Controls.default_actions()
	var owned = Controls.new(table)
	table[0].default_key.code = KEY_J
	table[0].default_pad.code = JOY_AXIS_LEFT_X
	table[0].key_event = key(KEY_J)
	table[1].default_key.code = KEY_J
	owned.reset_controls()
	check(map_of("ahead") == ["axis:1-", "key:%d" % KEY_W] and map_of("back") == ["axis:1+", "key:%d" % KEY_S], "alias: editing an injected table after construction does not change the defaults (%s)" % [map_of("ahead")])
	reset_file()
	# Bindings handed to Action.make are copied too.
	var given_key := Controls.Binding.key(KEY_W)
	var given_pad := Controls.Binding.axis(JOY_AXIS_LEFT_Y, -1)
	var made := Controls.Action.make(&"ahead", "Thrust", given_key, given_pad)
	given_key.code = KEY_J
	given_pad.code = JOY_AXIS_LEFT_X
	check(made.default_key.code == KEY_W and made.default_pad.code == JOY_AXIS_LEFT_Y, "alias: Action.make copies the bindings it is given")
	var copied := made.copy()
	copied.default_key.code = KEY_J
	check(made.default_key.code == KEY_W, "alias: Action.copy copies the default bindings")
	# Snapshots go both ways: editing what was read, or what was given to a capture, changes nothing stored.
	var live = fresh()
	var shifted := key(KEY_J)
	begin(live, "fire")
	live.capture(shifted)
	shifted.physical_keycode = KEY_K
	check(map_of("fire").has("key:%d" % KEY_J) and not map_of("fire").has("key:%d" % KEY_K), "alias: editing a captured event afterwards changes nothing")
	# The file the controls write is independent of the live bindings: reload after editing a snapshot.
	var snap: InputEvent = key_event(live, "fire")
	snap.physical_keycode = KEY_K
	live.save()
	var again = fresh()
	check(again.event_of(&"fire", Controls.Slot.KEY).physical_keycode == KEY_J, "alias: the saved file holds the real binding, not an edited snapshot")
	# The config object holds its own copies. This reads the private _saved on purpose: the aliasing it
	# guards against has no public handle.
	var held = fresh()
	held.save()
	for id in ["ahead", "fire", "boost"]:
		for slot in ["0", "1"]:
			var stored = held._saved.get_value(id, slot)
			stored.set("physical_keycode" if stored is InputEventKey else "device", KEY_J if stored is InputEventKey else 9)
	check(map_of("ahead") == ["axis:1-", "key:%d" % KEY_W] and held.event_of(&"ahead", Controls.Slot.KEY).physical_keycode == KEY_W, "alias: editing the saved copy after save changes neither the bindings nor InputMap")
	var legacy = fresh(LEGACY)
	for id in ["ahead", "fire"]:
		var stored = legacy._saved.get_value(id, "0")
		stored.set("physical_keycode" if stored is InputEventKey else "button_index", KEY_J if stored is InputEventKey else MOUSE_BUTTON_MIDDLE)
	check(legacy.event_of(&"ahead", Controls.Slot.KEY).physical_keycode == KEY_W and legacy.event_of(&"fire", Controls.Slot.KEY).physical_keycode == KEY_J, "alias: editing the file's events after load changes neither the bindings nor InputMap")
	reset_file()

# Keys outside the real physical keys and axis samples no stick can produce.
func unphysical_payloads() -> void:
	var bad_codes := {"int max": 2147483647, "key special": KEY_SPECIAL, "gap above 255": 300, "negative": -5, "modifier bit": KEY_MASK_SHIFT | KEY_A,
		"control character 1": 1, "control character 31": 31, "delete 127": 127, "latin gap 160": 160, "gap 256": 256, "last special gap": KEY_SPECIAL + 0x1ff,
		"mid special gap": KEY_SPECIAL + 0x100, "KEY_UNKNOWN": KEY_UNKNOWN, "unicode max": 0x10FFFF}
	for name in bad_codes:
		var event := InputEventKey.new()
		event.physical_keycode = bad_codes[name]
		with_saved("drift", 0, event)
		check(map_of("drift") == ["key:%d" % KEY_F, "pad:%d" % JOY_BUTTON_B], "physical: a saved key code of %s keeps the default (%s)" % [name, map_of("drift")])
		var controls = fresh()
		begin(controls, "drift")
		var pressed := key(0)
		pressed.physical_keycode = bad_codes[name]
		check(not controls.capture(pressed) and controls.is_capturing(), "physical: capturing a key code of %s is ignored and capture stays open" % name)
	var good_codes := [KEY_A, KEY_SHIFT, KEY_F12, KEY_KP_5, KEY_KP_ENTER, KEY_TAB, KEY_SPACE, KEY_ESCAPE + 1, KEY_BACKSLASH, KEY_SECTION, KEY_LAUNCHF, KEY_KP_9, KEY_UP, KEY_VOLUMEDOWN]
	for code in good_codes:
		var event := InputEventKey.new()
		event.physical_keycode = code
		var controls = with_saved("drift", 0, event)
		check(map_of("drift").has("key:%d" % code) and not controls.label_for(event).contains("Unknown"), "physical: a legitimate key code %d loads and has a name" % code)
	# Axis samples: nonfinite or outside what a stick reports.
	var bad_samples := {"inf": INF, "-inf": -INF, "nan": NAN, "2.0": 2.0, "-5.0": -5.0}
	for name in bad_samples:
		var controls = fresh()
		begin(controls, "ahead")
		check(not controls.capture(axis(JOY_AXIS_RIGHT_X, bad_samples[name])) and controls.is_capturing(), "axis sample: %s is ignored and capture stays open" % name)
		check(map_of("ahead") == ["axis:1-", "key:%d" % KEY_W], "axis sample: %s left the default bound" % name)
		with_saved("ahead", 1, axis(JOY_AXIS_RIGHT_X, bad_samples[name]))
		check(map_of("ahead") == ["axis:1-", "key:%d" % KEY_W], "axis sample: a saved %s keeps the default" % name)
	var edge = fresh()
	begin(edge, "ahead")
	check(edge.capture(axis(JOY_AXIS_RIGHT_X, 1.0)) and map_of("ahead").has("axis:2+"), "axis sample: a full +1.0 push still binds")
	reset_file()

# A saved device selection survives loading, InputMap and saving. A binding captured in the menu is device 0.
func saved_devices() -> void:
	reset_file()
	var cfg := ConfigFile.new()
	var pad_two := button(JOY_BUTTON_X)
	pad_two.device = 2
	cfg.set_value("drift", "1", pad_two)
	var stick_three := axis(JOY_AXIS_RIGHT_X, -1.0)
	stick_three.device = 3
	cfg.set_value("aim_l", "1", stick_three)
	cfg.save(path)
	var controls = fresh()
	check(controls.event_of(&"drift", Controls.Slot.PAD).device == 2 and controls.event_of(&"aim_l", Controls.Slot.PAD).device == 3, "device: a saved device selection is kept on load")
	var in_map := []
	for event in InputMap.action_get_events("drift"):
		in_map.append(event.device)
	check(in_map.has(2), "device: InputMap carries the saved device")
	check(controls.event_of(&"drift", Controls.Slot.PAD) != controls.event_of(&"drift", Controls.Slot.PAD), "device: each read is its own copy")
	controls.save()
	var back := ConfigFile.new()
	back.load(path)
	check(back.get_value("drift", "1").device == 2 and back.get_value("aim_l", "1").device == 3, "device: saving writes the device back")
	rebind(controls, "dodge", button(JOY_BUTTON_Y))
	check(controls.event_of(&"dodge", Controls.Slot.PAD).device == 0, "device: a binding captured in the menu is device 0")
	var legacy = fresh(LEGACY)
	check(legacy.event_of(&"ahead", Controls.Slot.KEY).device == 16, "device: the original flight.cfg's key device is kept")
	reset_file()

# The accepted key codes are the engine's own Key enum (less NONE, SPECIAL and UNKNOWN), not a guessed range.
# The engine is asked for its API dump, so an engine upgrade that adds a key fails here until the list is updated.
func physical_key_table() -> void:
	var table = load("res://gameplay/physical_keys.gd")
	var dir := OS.get_temp_dir().path_join("vesperwake_api_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	var output := []
	var code := OS.execute("sh", ["-c", "cd \"$1\" && \"$0\" --headless --dump-extension-api >/dev/null 2>&1", OS.get_executable_path(), dir], output)
	var file := FileAccess.open(dir.path_join("extension_api.json"), FileAccess.READ)
	check(code == 0 and file != null, "table: the engine dumped its API for comparison")
	if file == null:
		return
	var api = JSON.parse_string(file.get_as_text())
	file.close()
	var engine := []
	for enum_info in api["global_enums"]:
		if enum_info["name"] == "Key":
			for value in enum_info["values"]:
				if value["value"] not in [KEY_NONE, KEY_SPECIAL, KEY_UNKNOWN]:
					engine.append(int(value["value"]))
	engine.sort()
	var listed: Array = Array(table.CODES)
	listed.sort()
	check(engine.size() > 100 and listed == engine, "table: physical_keys.gd lists exactly the engine's Key enum without NONE, SPECIAL and UNKNOWN (%d vs %d)" % [listed.size(), engine.size()])
	DirAccess.remove_absolute(dir.path_join("extension_api.json"))
	DirAccess.remove_absolute(dir)
