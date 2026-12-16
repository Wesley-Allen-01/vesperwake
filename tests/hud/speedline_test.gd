extends SceneTree
# Regression (WCR-008): HUD speedlines follow the Motion blur setting while boosting.
# Run: scripts/godot --headless --script res://tests/hud/speedline_test.gd

const Spy = preload("res://tests/hud/speedline_spy.gd")

var failures := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: failures += 1

# Runs the HUD long enough for its fades to reach full alpha, then counts speedline draws.
func speedline_draws(blur: bool) -> int:
	var hud := Spy.new()
	root.add_child(hud)
	var data := {"mode": "flight", "phase": "flight", "boosting": true, "blur": blur}
	for i in 120:
		hud.present(data)
		await process_frame
	var n: int = hud.calls
	hud.queue_free()
	await process_frame
	return n

func _initialize() -> void:
	check(await speedline_draws(false) == 0, "blur off: boosting draws no speedlines")
	check(await speedline_draws(true) > 0, "blur on: boosting draws speedlines")
	print("SPEEDLINE %s  failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)
