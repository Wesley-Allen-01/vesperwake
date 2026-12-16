extends SceneTree
# Headless test of the HUD's message and pulse timers, driven through present() and _process().
# Run: scripts/godot --headless --script res://tests/hud/hud_test.gd

const Hud = preload("res://ui/hud.gd")
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: failures += 1

func frame(hud, data: Dictionary, seconds := 1.0 / 60.0) -> void:
	hud.present(data)
	hud._process(seconds)

func _init() -> void:
	var hud = Hud.new()
	root.add_child(hud)
	var base := {"mode": "flight", "phase": "survey", "drift": false, "cockpit": false, "evolved": false}
	# Characterize today's snapshot-comparing behavior.
	frame(hud, base)
	var one := base.duplicate()
	one.message = "Manual tracking"
	one.message_time = 1.3
	frame(hud, one)
	check(hud._msg_age < 0.1, "a new message restarts the slide-in")
	for i in 400:
		frame(hud, base.merged({"message": "Manual tracking", "message_time": 0.0}))
	check(hud._msg_age > 5.0, "message has aged out")
	frame(hud, one)
	check(hud._msg_age > 5.0, "CURRENT BUG: the same text posted again does not restart the slide-in")
	var drifting := base.merged({"drift": true}, true)
	frame(hud, drifting)
	check(hud._drift_t < 0.1, "drift toggle pulses")
	quit(1 if failures > 0 else 0)
