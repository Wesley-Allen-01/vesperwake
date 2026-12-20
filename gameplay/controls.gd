extends RefCounted

const MenuNav = preload("res://gameplay/menu_nav.gd")

# Action IDs. The single spelling used by InputMap, the saved config sections, main, the smoke pilot and
# the hints. Renaming one orphans saved remaps, because the ID is also the section name in flight.cfg.
const AHEAD := &"ahead"
const BACK := &"back"
const LEFT := &"left"
const RIGHT := &"right"
const UP := &"up"
const DOWN := &"down"
const ROLL_L := &"roll_l"
const ROLL_R := &"roll_r"
const AIM_L := &"aim_l"
const AIM_R := &"aim_r"
const AIM_U := &"aim_u"
const AIM_D := &"aim_d"
const FIRE := &"fire"
const BOOST := &"boost"
const DODGE := &"dodge"
const DRIFT := &"drift"
const VIEW := &"view"
const POWER := &"power"
const TARGET := &"target"

# Actions that fire once per press, in the order the game checks them for a pressed event.
const DISCRETE: Array[StringName] = [DRIFT, VIEW, POWER, TARGET, DODGE]
# Buttons that must be let go when the game switches between flying and menus.
const BUTTONS: Array[StringName] = [FIRE, BOOST, DODGE, DRIFT, VIEW, POWER, TARGET]
# The four aim actions in reading order (left, right, up, down).
const AIM: Array[StringName] = [AIM_L, AIM_R, AIM_U, AIM_D]

# What an input event is. Keyboard and mouse bindings share the Slot.KEY column, controller ones Slot.PAD.
enum Kind { KEY, MOUSE_BUTTON, PAD_BUTTON, PAD_AXIS }
enum Slot { KEY, PAD }

const SAVE_FILE = "user://flight.cfg"
static var save_path := SAVE_FILE   # tests point this at a temporary file so the owner's flight.cfg is never touched
const PAGE = 5
const DEADZONE := 0.17
const CAPTURE_THRESHOLD := 0.8     # a stick must go past this to become a binding
const HELD_THRESHOLD := 0.4        # a stick already past this when capture began must return below it first
const FLOAT_SLACK := 0.000001      # event values are 32-bit, so 0.8 arrives a hair above the double 0.8

const MOUSE_LABELS := {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB"}
const STICK_LABELS := {JOY_AXIS_LEFT_X: "LS X", JOY_AXIS_LEFT_Y: "LS Y", JOY_AXIS_RIGHT_X: "RS X", JOY_AXIS_RIGHT_Y: "RS Y"}
const TRIGGER_LABELS := {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}
const PAD_LABELS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "LS", JOY_BUTTON_RIGHT_STICK: "RS",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "Up", JOY_BUTTON_DPAD_DOWN: "Down",
	JOY_BUTTON_DPAD_LEFT: "Left", JOY_BUTTON_DPAD_RIGHT: "Right", JOY_BUTTON_MISC1: "Share", JOY_BUTTON_PADDLE1: "P1",
	JOY_BUTTON_PADDLE2: "P2", JOY_BUTTON_PADDLE3: "P3", JOY_BUTTON_PADDLE4: "P4", JOY_BUTTON_TOUCHPAD: "Touch",
}

# One default or live input: what kind it is, its code (key, button or axis) and, for an axis, its direction.
class Binding extends RefCounted:
	var kind: Kind
	var code: int
	var direction: int   # -1 or +1 for PAD_AXIS, 0 otherwise

	static func key(code: int) -> Binding: return _make(Kind.KEY, code, 0)
	static func mouse(button: int) -> Binding: return _make(Kind.MOUSE_BUTTON, button, 0)
	static func button(button: int) -> Binding: return _make(Kind.PAD_BUTTON, button, 0)
	static func axis(axis: int, direction: int) -> Binding: return _make(Kind.PAD_AXIS, axis, direction)

	static func _make(kind: Kind, code: int, direction: int) -> Binding:
		var binding := Binding.new()
		binding.kind = kind
		binding.code = code
		binding.direction = direction
		return binding

	func to_event() -> InputEvent:
		match kind:
			Kind.KEY:
				var event := InputEventKey.new()
				event.physical_keycode = code
				return event
			Kind.MOUSE_BUTTON:
				var event := InputEventMouseButton.new()
				event.button_index = code
				return event
			Kind.PAD_BUTTON:
				var event := InputEventJoypadButton.new()
				event.button_index = code
				return event
			_:
				var event := InputEventJoypadMotion.new()
				event.axis = code
				event.axis_value = direction
				return event

# One remappable action: its ID, its label on the controls pages, the defaults, and the live bindings.
class Action extends RefCounted:
	var id: StringName
	var label: String
	var default_key: Binding
	var default_pad: Binding
	var key_event: InputEvent   # live keyboard or mouse binding
	var pad_event: InputEvent   # live controller binding

	static func make(id: StringName, label: String, default_key: Binding, default_pad: Binding) -> Action:
		var action := Action.new()
		action.id = id
		action.label = label
		action.default_key = default_key
		action.default_pad = default_pad
		action.reset()
		return action

	func reset() -> void:
		key_event = default_key.to_event()
		pad_event = default_pad.to_event()

	func event_in(slot: Slot) -> InputEvent:
		return key_event if slot == Slot.KEY else pad_event

	func set_event(slot: Slot, event: InputEvent) -> void:
		if slot == Slot.KEY:
			key_event = event
		else:
			pad_event = event

# The default table, in the order the controls pages list it. Row order is only presentation: nothing else
# depends on an action's position.
static func default_actions() -> Array[Action]:
	return [
		Action.make(AHEAD, "Thrust", Binding.key(KEY_W), Binding.axis(JOY_AXIS_LEFT_Y, -1)),
		Action.make(BACK, "Reverse", Binding.key(KEY_S), Binding.axis(JOY_AXIS_LEFT_Y, 1)),
		Action.make(LEFT, "Strafe L", Binding.key(KEY_A), Binding.axis(JOY_AXIS_LEFT_X, -1)),
		Action.make(RIGHT, "Strafe R", Binding.key(KEY_D), Binding.axis(JOY_AXIS_LEFT_X, 1)),
		Action.make(UP, "Ascend", Binding.key(KEY_SPACE), Binding.button(JOY_BUTTON_DPAD_UP)),
		Action.make(DOWN, "Descend", Binding.key(KEY_C), Binding.button(JOY_BUTTON_DPAD_DOWN)),
		Action.make(ROLL_L, "Roll L", Binding.key(KEY_Q), Binding.button(JOY_BUTTON_LEFT_SHOULDER)),
		Action.make(ROLL_R, "Roll R", Binding.key(KEY_E), Binding.button(JOY_BUTTON_RIGHT_SHOULDER)),
		Action.make(AIM_L, "Turn L", Binding.key(KEY_LEFT), Binding.axis(JOY_AXIS_RIGHT_X, -1)),
		Action.make(AIM_R, "Turn R", Binding.key(KEY_RIGHT), Binding.axis(JOY_AXIS_RIGHT_X, 1)),
		Action.make(AIM_U, "Pitch up", Binding.key(KEY_UP), Binding.axis(JOY_AXIS_RIGHT_Y, -1)),
		Action.make(AIM_D, "Pitch down", Binding.key(KEY_DOWN), Binding.axis(JOY_AXIS_RIGHT_Y, 1)),
		Action.make(FIRE, "Fire", Binding.mouse(MOUSE_BUTTON_LEFT), Binding.axis(JOY_AXIS_TRIGGER_RIGHT, 1)),
		Action.make(BOOST, "Boost", Binding.mouse(MOUSE_BUTTON_RIGHT), Binding.axis(JOY_AXIS_TRIGGER_LEFT, 1)),
		Action.make(DODGE, "Evade", Binding.key(KEY_SHIFT), Binding.button(JOY_BUTTON_A)),
		Action.make(DRIFT, "Drift", Binding.key(KEY_F), Binding.button(JOY_BUTTON_B)),
		Action.make(VIEW, "Camera", Binding.key(KEY_V), Binding.button(JOY_BUTTON_X)),
		Action.make(POWER, "Power", Binding.key(KEY_R), Binding.button(JOY_BUTTON_Y)),
		Action.make(TARGET, "Lock", Binding.key(KEY_TAB), Binding.button(JOY_BUTTON_RIGHT_STICK)),
	]

var settings := {"shake": true, "blur": true, "flashes": true, "sensitivity": 1.0}
var actions: Array[Action] = []   # the only binding store; InputMap is rebuilt from it
var page := 0
var capturing: Action = null      # the action waiting for its next input, or null
var persist := true   # tests switch this off so they never write the owner's settings
var _busy := {}       # axes held when capture began; ignored until they return to neutral
var saved := ConfigFile.new()

# `table` replaces the default action table. Tests use it to prove that row order does not matter.
func _init(table: Array[Action] = []) -> void:
	actions = table if not table.is_empty() else default_actions()
	saved.load(save_path)
	for key in settings:
		settings[key] = saved.get_value("settings", key, settings[key])
	reset_controls(false)

func action(id: StringName) -> Action:
	for candidate in actions:
		if candidate.id == id:
			return candidate
	assert(false, "unknown action id " + id)
	return null

func is_capturing() -> bool:
	return capturing != null

# Restore the defaults, or (restore = false) the saved bindings with defaults for anything missing or invalid.
func reset_controls(restore := true) -> void:
	for entry in actions:
		entry.reset()
		if restore:
			continue
		for slot in [Slot.KEY, Slot.PAD]:
			var stored = saved.get_value(entry.id, str(slot), null) if saved.has_section_key(entry.id, str(slot)) else null
			if _fits(slot, stored):
				entry.set_event(slot, stored)
	rebuild_input_map()
	if restore:
		save()

# True when `event` can be the binding of `slot`: a key or mouse button, or a controller button or axis.
static func _fits(slot: Slot, event) -> bool:
	if slot == Slot.KEY:
		return (event is InputEventKey and event.physical_keycode != KEY_NONE) or event is InputEventMouseButton
	return event is InputEventJoypadButton or event is InputEventJoypadMotion

# Make InputMap match the bindings exactly. The only place that writes it.
func rebuild_input_map() -> void:
	for entry in actions:
		if not InputMap.has_action(entry.id):
			InputMap.add_action(entry.id, DEADZONE)
		InputMap.action_erase_events(entry.id)
		InputMap.action_add_event(entry.id, entry.key_event)
		InputMap.action_add_event(entry.id, entry.pad_event)
	# A trackpad cannot reliably hold both mouse buttons together, so B boosts unless another action owns it.
	for entry in actions:
		if entry.key_event is InputEventKey and entry.key_event.physical_keycode == KEY_B:
			return
	var alternate := InputEventKey.new()
	alternate.physical_keycode = KEY_B
	InputMap.action_add_event(BOOST, alternate)

func save() -> void:
	if not persist: return
	for key in settings:
		saved.set_value("settings", key, settings[key])
	for entry in actions:
		for slot in [Slot.KEY, Slot.PAD]:
			saved.set_value(entry.id, str(slot), entry.event_in(slot))
	saved.save(save_path)

func page_count() -> int:
	return ceili(float(actions.size()) / PAGE)

func next_page() -> void:
	page = (page + 1) % page_count()

# The action in row `index` of the current page, or null for the footer rows.
func action_on_page(index: int) -> Action:
	var i := page * PAGE + index
	return actions[i] if index >= 0 and index < PAGE and i < actions.size() else null

# Start capturing a binding for `target`. Axes already pushed (a held stick) cannot become the binding.
func begin_capture(target: Action, held_axes := []) -> void:
	capturing = target
	_busy.clear()
	var axes: Array = held_axes
	if axes.is_empty():
		for pad in Input.get_connected_joypads():
			for axis in 6:
				if absf(Input.get_joy_axis(pad, axis)) > HELD_THRESHOLD:
					axes.append(axis)
	for axis in axes:
		_busy[axis] = true

func rows() -> Array:
	var result := []
	for i in range(page * PAGE, mini((page + 1) * PAGE, actions.size())):
		var entry: Action = actions[i]
		var label := "%s   %s / %s" % [entry.label, label_for(entry.key_event), label_for(entry.pad_event)]
		result.append("Press a key or pad input" if entry == capturing else label)
	result.append("Next page   %d / %d" % [page + 1, page_count()])
	result.append("Defaults")
	result.append("Back")
	return result

func label_for(event: InputEvent) -> String:
	if event is InputEventKey:
		return OS.get_keycode_string(event.physical_keycode if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode))
	if event is InputEventMouseButton:
		return MOUSE_LABELS.get(event.button_index, "Mouse %d" % event.button_index)
	if event is InputEventJoypadMotion:
		if TRIGGER_LABELS.has(event.axis):
			return TRIGGER_LABELS[event.axis]
		var sign := "+" if event.axis_value > 0.0 else "−"
		return STICK_LABELS[event.axis] + sign if STICK_LABELS.has(event.axis) else "Axis %d%s" % [event.axis, sign]
	if event is InputEventJoypadButton:
		return pad_label(event.button_index)
	return "?"

static func pad_label(button: int) -> String:
	return PAD_LABELS.get(button, "Pad %d" % button)

# An event as a clean binding for one slot, or null when the event cannot be one (a release, key echo,
# stick movement short of the threshold, motion, anything else). Returns the slot through `slot_out[0]`.
static func _normalized(event: InputEvent, slot_out: Array) -> InputEvent:
	var clean: InputEvent = null
	if event is InputEventKey and event.pressed and not event.echo:
		clean = Binding.key(event.physical_keycode).to_event()
		slot_out[0] = Slot.KEY
	elif event is InputEventMouseButton and event.pressed:
		clean = Binding.mouse(event.button_index).to_event()
		slot_out[0] = Slot.KEY
	elif event is InputEventJoypadButton and event.pressed:
		clean = Binding.button(event.button_index).to_event()
		slot_out[0] = Slot.PAD
	elif event is InputEventJoypadMotion and absf(event.axis_value) - CAPTURE_THRESHOLD > FLOAT_SLACK:
		clean = Binding.axis(event.axis, 1 if event.axis_value > 0.0 else -1).to_event()
		slot_out[0] = Slot.PAD
	return clean

# Feed one input event while capturing. Returns true when the event ended the capture (bound or cancelled).
func capture(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in MenuNav.keys["pause"]:
		return _cancel_capture()
	if event is InputEventJoypadButton and event.pressed and event.button_index == MenuNav.pad["pause"]:
		return _cancel_capture()
	if event is InputEventJoypadMotion and _busy.has(event.axis):
		if absf(event.axis_value) < HELD_THRESHOLD:
			_busy.erase(event.axis)
		return false
	var slot_out := [Slot.KEY]
	var clean := _normalized(event, slot_out)
	if clean == null:
		return false
	var slot: Slot = slot_out[0]
	# Swap duplicate bindings to keep every action usable.
	for other in actions:
		if other != capturing and clean.is_match(other.event_in(slot), true):
			other.set_event(slot, capturing.event_in(slot))
	capturing.set_event(slot, clean)
	capturing = null
	_busy.clear()
	rebuild_input_map()
	save()
	return true

func _cancel_capture() -> bool:
	capturing = null
	_busy.clear()
	return true
