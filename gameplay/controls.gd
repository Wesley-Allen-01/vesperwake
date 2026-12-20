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
const PLAIN_KEY_MAX := 255             # the last key code of the plain range (ÿ)
const SPECIAL_KEY_SPAN := 0x200        # special keys are KEY_SPECIAL plus a small index
const MAX_SAMPLE := 1.0001           # a stick sample past full travel is not a real reading
const HELD_THRESHOLD := 0.4        # a stick already past this when capture began must return below it first
# Event values are 32-bit floats, so a stick at 0.8 arrives as 0.800000011920929. The test is against the
# threshold as the event stores it: exactly 0.8 is ignored, the next representable value above it binds.
static var _threshold := PackedFloat32Array([CAPTURE_THRESHOLD])[0]
# The keys of an action's section in flight.cfg. Fixed by the file format, not by the enum's order.
const CONFIG_KEYS := {Slot.KEY: "0", Slot.PAD: "1"}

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

	func copy() -> Binding:
		return Binding._make(kind, code, direction)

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

	func slot() -> Slot:
		return Slot.KEY if kind == Kind.KEY or kind == Kind.MOUSE_BUTTON else Slot.PAD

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
		action.default_key = default_key.copy()   # copies, so the caller keeps no handle on the defaults
		action.default_pad = default_pad.copy()
		action.reset()
		return action

	func copy() -> Action:
		return Action.make(id, label, default_key, default_pad)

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
var page := 0
var _actions: Array[Action] = []   # the only binding store; InputMap is rebuilt from it. Consumers use the queries below.
var _capturing: Action = null      # the action waiting for its next input
var persist := true   # tests switch this off so they never write the owner's settings
var _busy := {}       # axes held when capture began; ignored until they return to neutral
var _saved := ConfigFile.new()   # the file as read and written; never handed out

# `table` replaces the default action table. Tests use it to prove that row order does not matter.
func _init(table: Array[Action] = []) -> void:
	for entry in (table if not table.is_empty() else default_actions()):
		_actions.append(entry.copy())
	_saved.load(save_path)
	for key in settings:
		settings[key] = _saved.get_value("settings", key, settings[key])
	reset_controls(false)

# ---- queries: IDs, labels and snapshots. Nothing here hands out the stored records. ----

# Every action ID, in the order of the controls pages.
func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for entry in _actions:
		result.append(entry.id)
	return result

# A copy of the current binding in `slot`. Editing it changes nothing.
func event_of(id: StringName, slot: Slot) -> InputEvent:
	return _find(id).event_in(slot).duplicate()

# What the player reads for the binding in `slot`, such as "W" or "LS Y−".
func binding_label(id: StringName, slot: Slot) -> String:
	return label_for(_find(id).event_in(slot))

func is_capturing() -> bool:
	return _capturing != null

# The action waiting for input, or &"" when none is.
func capturing_id() -> StringName:
	return _capturing.id if _capturing != null else &""

func page_count() -> int:
	return ceili(float(_actions.size()) / PAGE)

func next_page() -> void:
	page = (page + 1) % page_count()

# The action in row `index` of the current page, or &"" for the footer rows.
func id_on_page(index: int) -> StringName:
	var i := page * PAGE + index
	return _actions[i].id if index >= 0 and index < PAGE and i < _actions.size() else &""

func _find(id: StringName) -> Action:
	for candidate in _actions:
		if candidate.id == id:
			return candidate
	assert(false, "unknown action id " + id)
	return null

# ---- changes: every one ends in rebuild_input_map(), so the bindings and InputMap cannot disagree. ----

# Restore the defaults, or (restore = false) the saved bindings with defaults for anything missing or invalid.
func reset_controls(restore := true) -> void:
	for entry in _actions:
		entry.reset()
		if restore:
			continue
		for slot in [Slot.KEY, Slot.PAD]:
			var section: String = entry.id
			var key: String = CONFIG_KEYS[slot]
			var stored = _saved.get_value(section, key, null) if _saved.has_section_key(section, key) else null
			var binding := _binding_of(stored)
			if binding != null and binding.slot() == slot:
				# A copy of the saved event, so a device selection survives; the file's object is never shared.
				var event: InputEvent = stored.duplicate()
				if event is InputEventJoypadMotion:
					event.axis_value = binding.direction
				entry.set_event(slot, event)
	rebuild_input_map()
	if restore:
		save()

# The binding an event describes, or null when its payload is not a usable input: a key with no key, a mouse
# button or controller button or axis out of range, a stick direction that is not exactly -1 or +1, a
# non-event. Both loading flight.cfg and capture go through this.
# A real physical key: a plain code in the printable range (1 to 255) or a named special key just above KEY_SPECIAL,
# with no modifier bits and a name the engine knows.
static func _is_physical_key(code: int) -> bool:
	var plain: bool = code >= 1 and code <= PLAIN_KEY_MAX
	var special: bool = code > KEY_SPECIAL and code < KEY_SPECIAL + SPECIAL_KEY_SPAN
	return (plain or special) and (code & KEY_MODIFIER_MASK) == 0 and not OS.get_keycode_string(code).contains("Unknown")

static func _binding_of(event) -> Binding:
	if event is InputEventKey:
		return Binding.key(event.physical_keycode) if _is_physical_key(event.physical_keycode) else null
	if event is InputEventMouseButton:
		return Binding.mouse(event.button_index) if event.button_index >= MOUSE_BUTTON_LEFT and event.button_index <= MOUSE_BUTTON_XBUTTON2 else null
	if event is InputEventJoypadButton:
		return Binding.button(event.button_index) if event.button_index >= 0 and event.button_index < JOY_BUTTON_MAX else null
	if event is InputEventJoypadMotion:
		if event.axis < 0 or event.axis >= JOY_AXIS_MAX or not is_finite(event.axis_value) or not is_equal_approx(absf(event.axis_value), 1.0):
			return null
		return Binding.axis(event.axis, 1 if event.axis_value > 0.0 else -1)
	return null

# Make InputMap match the bindings exactly. The only place that writes it. InputMap gets its own copies.
func rebuild_input_map() -> void:
	for entry in _actions:
		if not InputMap.has_action(entry.id):
			InputMap.add_action(entry.id, DEADZONE)
		InputMap.action_erase_events(entry.id)
		InputMap.action_add_event(entry.id, entry.key_event.duplicate())
		InputMap.action_add_event(entry.id, entry.pad_event.duplicate())
	# A trackpad cannot reliably hold both mouse buttons together, so B boosts unless another action owns it.
	for entry in _actions:
		if entry.key_event is InputEventKey and entry.key_event.physical_keycode == KEY_B:
			return
	var alternate := InputEventKey.new()
	alternate.physical_keycode = KEY_B
	InputMap.action_add_event(BOOST, alternate)

func save() -> void:
	if not persist: return
	for key in settings:
		_saved.set_value("settings", key, settings[key])
	for entry in _actions:
		for slot in [Slot.KEY, Slot.PAD]:
			_saved.set_value(entry.id, CONFIG_KEYS[slot], entry.event_in(slot).duplicate())
	_saved.save(save_path)

# Start capturing a binding for `id`. Axes already pushed (a held stick) cannot become the binding.
func begin_capture(id: StringName, held_axes := []) -> void:
	_capturing = _find(id)
	_busy.clear()
	var axes: Array = held_axes
	if axes.is_empty():
		for pad in Input.get_connected_joypads():
			for axis in 6:
				if absf(Input.get_joy_axis(pad, axis)) > HELD_THRESHOLD:
					axes.append(axis)
	for axis in axes:
		_busy[axis] = true

func cancel_capture() -> void:
	_capturing = null
	_busy.clear()

func rows() -> Array:
	var result := []
	for i in range(page * PAGE, mini((page + 1) * PAGE, _actions.size())):
		var entry: Action = _actions[i]
		var label := "%s   %s / %s" % [entry.label, label_for(entry.key_event), label_for(entry.pad_event)]
		result.append("Press a key or pad input" if entry == _capturing else label)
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

# The binding a captured event asks for, or null when it cannot be one: a release, key echo, a stick at or
# below the threshold, motion, or a payload that is not a usable input (see _binding_of).
static func _captured(event: InputEvent) -> Binding:
	if event is InputEventJoypadMotion:
		# Reject what no stick reports (NaN, infinity, beyond full travel) before taking its sign.
		if not is_finite(event.axis_value) or absf(event.axis_value) > MAX_SAMPLE or absf(event.axis_value) <= _threshold:
			return null
		var unit := InputEventJoypadMotion.new()   # the direction only: a stick bound at 0.9 is bound at 1.0
		unit.axis = event.axis
		unit.axis_value = signf(event.axis_value)
		return _binding_of(unit)
	elif not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) or not event.pressed:
		return null
	elif event is InputEventKey and event.echo:
		return null
	return _binding_of(event)

# Feed one input event while capturing. Returns true when the event ended the capture (bound or cancelled).
func capture(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in MenuNav.keys["pause"]:
		cancel_capture()
		return true
	if event is InputEventJoypadButton and event.pressed and event.button_index == MenuNav.pad["pause"]:
		cancel_capture()
		return true
	if event is InputEventJoypadMotion and _busy.has(event.axis):
		if absf(event.axis_value) < HELD_THRESHOLD:
			_busy.erase(event.axis)
		return false
	var binding := _captured(event)
	if binding == null or _capturing == null:
		return false
	var slot := binding.slot()
	var clean := binding.to_event()
	# Swap duplicate bindings to keep every action usable.
	for other in _actions:
		if other != _capturing and clean.is_match(other.event_in(slot), true):
			other.set_event(slot, _capturing.event_in(slot))
	_capturing.set_event(slot, clean)
	cancel_capture()
	rebuild_input_map()
	save()
	return true
