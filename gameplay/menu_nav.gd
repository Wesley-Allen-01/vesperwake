extends RefCounted

# Menu navigation from keyboard, mouse and controller, kept apart from the scene so synthetic events
# and a fake clock can test it. Feed raw events with feed(); call tick(dt) once per frame.
# Commands: "up", "down", "accept", "cancel" (B), "pause" (Start or Esc). "" means nothing to do.
#
# Left stick: a push past ENGAGE moves one row. The stick must fall under RELEASE (hysteresis) before it
# can fire again. Holding waits INITIAL_DELAY, then repeats every REPEAT on the frame clock, so the rate
# does not depend on how many axis events the pad sends. D-pad, keyboard and A/B fire once per press.
const ENGAGE = 0.6
const RELEASE = 0.3
const PAD_USE = 0.5        # stick travel that counts as using the pad (below this is noise)
const INITIAL_DELAY = 0.42
const REPEAT = 0.14
const MOUSE_TRAVEL = 6.0   # pixels of real mouse movement before the mouse takes focus from the pad

# The one mapping for menu input. feed() reads it, rebind capture cancels on the "pause" inputs, and
# the on-screen prompts are labelled from it (gameplay/hints.gd). Change a row here and all three follow.
static var keys := {"up":[KEY_UP], "down":[KEY_DOWN], "accept":[KEY_ENTER, KEY_KP_ENTER, KEY_SPACE], "pause":[KEY_ESCAPE]}
static var pad := {"up":JOY_BUTTON_DPAD_UP, "down":JOY_BUTTON_DPAD_DOWN, "accept":JOY_BUTTON_A,
	"cancel":JOY_BUTTON_B, "pause":JOY_BUTTON_START}

var device := "kbm"        # last meaningful device, "pad" or "kbm"
var travel := 0.0
var _axes := {}            # pad id -> vertical stick value
var _dir := 0              # -1 up, 1 down while the stick is held past ENGAGE
var _held := 0.0
var _next := 0.0
var _locked := false       # a held stick must visit neutral before it can move a row again

func set_device(next: String) -> void:
	if next == device:
		return
	device = next
	travel = 0.0

# Forget the stick. Call when a screen changes, focus is lost or a pad disconnects.
func reset_stick() -> void:
	_dir = 0
	_held = 0.0
	_next = 0.0
	_relock()

func _relock() -> void:
	_locked = absf(stick()) >= RELEASE

func forget_pad(id: int) -> void:
	_axes.erase(id)
	reset_stick()

func stick() -> float:
	var best := 0.0
	for v in _axes.values():
		if absf(v) > absf(best):
			best = v
	return best

func feed(event: InputEvent) -> String:
	if event is InputEventMouseMotion:
		travel += (event as InputEventMouseMotion).relative.length()
		if travel >= MOUSE_TRAVEL:
			set_device("kbm")
		return ""
	if event is InputEventMouseButton:
		if event.pressed:
			set_device("kbm")
		return ""
	if event is InputEventKey:
		if not event.pressed or event.echo:
			return ""
		set_device("kbm")
		for command in keys:
			if event.keycode in keys[command]:
				return command
		return ""
	if event is InputEventJoypadButton:
		if not event.pressed:
			return ""
		set_device("pad")
		for command in pad:
			if event.button_index == pad[command]:
				return command
		return ""
	if event is InputEventJoypadMotion:
		return _stick_event(event)
	return ""

func _stick_event(event: InputEventJoypadMotion) -> String:
	if event.axis != JOY_AXIS_LEFT_Y:
		if event.axis == JOY_AXIS_LEFT_X and absf(event.axis_value) >= PAD_USE:
			set_device("pad")
		return ""
	_axes[event.device] = event.axis_value
	if absf(event.axis_value) >= PAD_USE:
		set_device("pad")
	return _update_stick()

# Re-evaluates the held stick. Returns a command when one row should move.
func _update_stick() -> String:
	var v := stick()
	var mag := absf(v)
	if mag < RELEASE:
		_dir = 0
		_locked = false
		return ""
	if _locked:
		return ""
	var dir := 1 if v > 0.0 else -1
	if _dir != 0 and dir != _dir and mag < ENGAGE:
		_dir = 0
		_locked = true
		return ""
	if _dir == 0 or dir != _dir:
		if mag < ENGAGE:
			return ""
		_dir = dir
		_held = 0.0
		_next = INITIAL_DELAY
		return "down" if dir > 0 else "up"
	return ""

# Advance the repeat timer by real frame time. Returns a command when a repeat is due.
func tick(dt: float) -> String:
	if _dir == 0 or _locked:
		return ""
	var v := stick()
	if absf(v) < RELEASE:
		_dir = 0
		return ""
	_held += dt
	if _held < _next:
		return ""
	_next += REPEAT
	if _held > _next:
		_next = _held + REPEAT
	return "down" if _dir > 0 else "up"
