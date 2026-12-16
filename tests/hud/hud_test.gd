extends SceneTree
# Headless test of the HUD's message and pulse timers, driven through its event methods and _process().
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
	var base := {"mode": "flight", "phase": "survey", "drift": false, "cockpit": false, "evolved": false, "message_time": 1.3}
	frame(hud, base)
	hud.post_message("Manual tracking", 1.3)
	frame(hud, base)
	check(hud._msg == "Manual tracking" and hud._msg_age < 0.1, "a posted message slides in")
	for i in 400:
		frame(hud, base)
	check(hud._msg_age > 5.0, "message has aged out")
	hud.post_message("Manual tracking", 1.3)
	frame(hud, base)
	check(hud._msg_age < 0.1, "the same text posted again slides in again")
	hud.post_message("A", 1.0)
	hud.post_message("B", 2.0)
	check(hud._msg == "B" and hud._msg_mt0 == 2.0 and hud._msg_age == 0.0, "two posts in one frame show the last, with its duration")
	frame(hud, base)
	check(hud._drift_t > 1.0 and hud._cam_t > 1.0 and hud._evo_t > 1.0, "snapshots alone play no pulse")
	# A toggle and toggle-back in one frame still pulses.
	hud.pulse_drift()
	hud.pulse_drift()
	frame(hud, base)
	check(hud._drift_t < 0.1, "drift toggled twice in one frame still pulses")
	hud.pulse_view()
	frame(hud, base)
	check(hud._cam_t < 0.1, "view toggle pulses")
	hud.pulse_evolved()
	frame(hud, base)
	check(hud._evo_t < 0.1, "evolving pulses")
	# A restart that keeps drift or cockpit on in the snapshot is not a toggle.
	frame(hud, {"mode": "flight", "phase": "survey", "drift": true, "cockpit": true, "evolved": true})
	for i in 200:
		frame(hud, {"mode": "flight", "phase": "survey", "drift": true, "cockpit": true, "evolved": true})
	check(hud._drift_t > 1.0 and hud._cam_t > 1.0 and hud._evo_t > 1.0, "a snapshot with the flags on plays no pulse")
	quit(1 if failures > 0 else 0)
