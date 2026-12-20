extends RefCounted

const MenuNav = preload("res://gameplay/menu_nav.gd")

# Each row has one keyboard or mouse binding and one controller binding.
# Signed axis values encode the direction as ±(axis + 1).
const ACTIONS = [
	["ahead", "Thrust", KEY_W, -2], ["back", "Reverse", KEY_S, 2],
	["left", "Strafe L", KEY_A, -1], ["right", "Strafe R", KEY_D, 1],
	["up", "Ascend", KEY_SPACE, JOY_BUTTON_DPAD_UP], ["down", "Descend", KEY_C, JOY_BUTTON_DPAD_DOWN],
	["roll_l", "Roll L", KEY_Q, JOY_BUTTON_LEFT_SHOULDER], ["roll_r", "Roll R", KEY_E, JOY_BUTTON_RIGHT_SHOULDER],
	["aim_l", "Turn L", KEY_LEFT, -3], ["aim_r", "Turn R", KEY_RIGHT, 3],
	["aim_u", "Pitch up", KEY_UP, -4], ["aim_d", "Pitch down", KEY_DOWN, 4],
	["fire", "Fire", -MOUSE_BUTTON_LEFT, 6], ["boost", "Boost", -MOUSE_BUTTON_RIGHT, 5],
	["dodge", "Evade", KEY_SHIFT, JOY_BUTTON_A], ["drift", "Drift", KEY_F, JOY_BUTTON_B],
	["view", "Camera", KEY_V, JOY_BUTTON_X], ["power", "Power", KEY_R, JOY_BUTTON_Y],
	["target", "Lock", KEY_TAB, JOY_BUTTON_RIGHT_STICK]
]
const AXIS_ROWS = [0, 1, 2, 3, 8, 9, 10, 11, 12, 13]
const SAVE_FILE = "user://flight.cfg"
static var save_path := SAVE_FILE   # tests point this at a temporary file so the owner's flight.cfg is never touched
const PAGE = 5
var settings := {"shake": true, "blur": true, "flashes": true, "sensitivity": 1.0}
var bindings := []
var page := 0
var rebinding := -1
var persist := true   # tests switch this off so they never write the owner's settings
var _busy := {}       # axes held when capture began; ignored until they return to neutral
var saved := ConfigFile.new()

func _init() -> void:
	saved.load(save_path)
	for key in settings:
		settings[key] = saved.get_value("settings", key, settings[key])
	reset_controls(false)

func reset_controls(restore := true) -> void:
	bindings.clear()
	for i in ACTIONS.size():
		var entry: Array = ACTIONS[i]
		var keys: Array = []
		for slot in 2:
			var event: InputEvent
			if not restore and saved.has_section_key(entry[0], str(slot)):
				event = saved.get_value(entry[0], str(slot), null)
			if event == null:
				var value: int = entry[2 + slot]
				if slot == 0:
					if value < 0:
						event = InputEventMouseButton.new()
						event.button_index = -value
					else:
						event = InputEventKey.new()
						event.physical_keycode = value
				elif i in AXIS_ROWS:
					event = InputEventJoypadMotion.new()
					event.axis = absi(value) - 1
					event.axis_value = signi(value)
				else:
					event = InputEventJoypadButton.new()
					event.button_index = value
			keys.append(event)
		bindings.append(keys)
		apply(i)
	apply(13)
	if restore:
		save()

func apply(i: int) -> void:
	var action: String = ACTIONS[i][0]
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.17)
	InputMap.action_erase_events(action)
	for event in bindings[i]:
		InputMap.action_add_event(action, event)
	if action == "boost":
		# A trackpad cannot reliably hold both mouse buttons together.
		for row in bindings:
			if row[0] is InputEventKey and row[0].physical_keycode == KEY_B: return
		var alternate := InputEventKey.new()
		alternate.physical_keycode = KEY_B
		InputMap.action_add_event("boost", alternate)

func save() -> void:
	if not persist: return
	for key in settings:
		saved.set_value("settings", key, settings[key])
	for i in ACTIONS.size():
		for slot in 2:
			saved.set_value(ACTIONS[i][0], str(slot), bindings[i][slot])
	saved.save(save_path)

# Start capturing a binding for row i. Axes already pushed (a held stick) cannot become the binding.
func begin_rebind(i: int, held_axes := []) -> void:
	rebinding = i
	_busy.clear()
	var axes: Array = held_axes
	if axes.is_empty():
		for pad in Input.get_connected_joypads():
			for axis in 6:
				if absf(Input.get_joy_axis(pad, axis)) > 0.4:
					axes.append(axis)
	for axis in axes:
		_busy[axis] = true

func rows() -> Array:
	var result := []
	for i in range(page * PAGE, mini((page + 1) * PAGE, ACTIONS.size())):
		var binding: Array = bindings[i]
		var label := "%s   %s / %s" % [ACTIONS[i][1], label_for(binding[0]), label_for(binding[1])]
		result.append("Press a key or pad input" if i == rebinding else label)
	result.append("Next page   %d / %d" % [page + 1, ceili(float(ACTIONS.size()) / PAGE)])
	result.append("Defaults")
	result.append("Back")
	return result

func label_for(event: InputEvent) -> String:
	if event is InputEventKey:
		return OS.get_keycode_string(event.physical_keycode if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode))
	if event is InputEventMouseButton:
		return {1:"LMB", 2:"RMB", 3:"MMB"}.get(event.button_index, "Mouse %d" % event.button_index)
	if event is InputEventJoypadMotion:
		if event.axis == 4 or event.axis == 5:
			return "LT" if event.axis == 4 else "RT"
		return ["LS X", "LS Y", "RS X", "RS Y"][event.axis] + ("+" if event.axis_value > 0 else "−")
	return pad_label(event.button_index)

static func pad_label(button: int) -> String:
	return ["A","B","X","Y","Back","Guide","Start","LS","RS","LB","RB","Up","Down","Left","Right","Share","P1","P2","P3","P4","Touch"][button] if button <= 20 else "Pad %s" % button

func capture(event: InputEvent) -> bool:
	var clean: InputEvent
	var slot := 0
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in MenuNav.keys["pause"]:
			rebinding = -1
			_busy.clear()
			return true
		clean = InputEventKey.new()
		clean.physical_keycode = event.physical_keycode
	elif event is InputEventMouseButton and event.pressed:
		clean = InputEventMouseButton.new()
		clean.button_index = event.button_index
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == MenuNav.pad["pause"]:
			rebinding = -1
			return true
		clean = InputEventJoypadButton.new()
		clean.button_index = event.button_index
		slot = 1
	elif event is InputEventJoypadMotion and _busy.has(event.axis):
		if absf(event.axis_value) < 0.4:
			_busy.erase(event.axis)
		return false
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.8:
		clean = InputEventJoypadMotion.new()
		clean.axis = event.axis
		clean.axis_value = signf(event.axis_value)
		slot = 1
	else:
		return false
	# Swap duplicate bindings to keep every action usable.
	for i in ACTIONS.size():
		if i != rebinding and clean.is_match(bindings[i][slot], true):
			bindings[i][slot] = bindings[rebinding][slot]
			apply(i)
	bindings[rebinding][slot] = clean
	apply(rebinding)
	apply(13)
	rebinding = -1
	save()
	return true
