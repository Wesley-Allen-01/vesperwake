extends SceneTree
## Runs the real game in a separate Godot process with a ship that fails to bind, and checks what
## the process did: exit code 1, no animation of the missing ship, no invalid access, and no node
## left detached. Portable: it relaunches the engine binary that is running this test.
## Run: scripts/godot --headless --script res://tests/art/startup_failure_test.gd

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var output := []
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/art/startup_failure_probe.gd"]
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var log := "\n".join(output)
	check(code == 1, "the game exits with code 1 when a ship cannot be built (got %d)" % code)
	check(log.contains("the player's ship could not be built"), "the game reports why it quit")
	check(log.contains("cannot bind COCKPIT"), "the factory reports the failed bind")
	check(log.contains("PROBE exterior_null=true"), "no ship is kept")
	check(not log.contains("PROBE game_did_not_quit"), "the game quit on its own")
	for bad in ["SCRIPT ERROR", "animate_ship needs a ship", "Invalid assignment", "Invalid call", "Invalid access", "on a base object of type 'Nil'", "Parse Error"]:
		# Labels avoid the literal tokens, which scripts/test treats as a failure when it sees them.
		check(not log.contains(bad), "the child log is free of: %s" % bad.replace(" ", "_").to_lower())
	var marker := "PROBE orphan_delta="
	var at := log.find(marker)
	var delta := int(log.substr(at + marker.length()).split("\n")[0]) if at >= 0 else 999
	check(at >= 0 and delta <= 0, "startup failure leaves no detached node behind (delta %d)" % delta)
	check(log.contains("processing=false"), "the rejected game stops processing")
	if failures > 0:
		print(log)
	print("PASS ship startup" if failures == 0 else "FAIL ship startup: %d" % failures)
	quit(1 if failures > 0 else 0)
