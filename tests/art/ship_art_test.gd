extends SceneTree
## Ship art contract (WCR-066): every ship kind builds, animates through the factory's public calls,
## shows its evolution, and keeps its state per instance. Two instances of a kind are driven with
## different throttle and evolution values, then checked through transforms, visibility and shader
## instance parameters. A third check proves one instance's animation leaves another untouched.
## Run: scripts/godot --headless --script res://tests/art/ship_art_test.gd

const FRAME := 1.0 / 60.0

var failures := 0
var models


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", what)


func near(a: float, b: float, eps := 0.001) -> bool:
	return absf(a - b) <= eps


# Test seam: the only place that names how a kind is requested from the factory.
func make(kind: String) -> Node3D:
	return models.make_ship(kind)


func evolution(ship: Node3D) -> float:
	return float(ship.get_meta("vesper_art").get("ev", 0.0))


func prm(ship: Node3D, path: String, name: String) -> Variant:
	return (ship.get_node(path) as GeometryInstance3D).get_instance_shader_parameter(name)


# Steps a ship at 60 Hz from `from` to `to` seconds; returns the final time.
func drive(ship: Node3D, throttle: float, evolved: bool, from: float, to: float) -> float:
	var t := from
	models.animate_ship(ship, throttle, evolved, t)
	while t < to - 0.0001:
		t += FRAME
		models.animate_ship(ship, throttle, evolved, t)
	return t


func evo_pivots(ship: Node3D) -> Array:
	return ship.find_children("Evo*", "Node3D", true, false)


func visible_count(nodes: Array) -> int:
	var n := 0
	for node in nodes:
		if (node as Node3D).visible:
			n += 1
	return n


func screen_ids(cockpit: Node3D) -> Array:
	var ids := []
	for c in cockpit.get_children():
		if c.name.begins_with("Screen"):
			ids.append(float((c as GeometryInstance3D).get_instance_shader_parameter("screen_id")))
	ids.sort()
	return ids


func run() -> void:
	models = load("res://art/models.gd").new()
	test_all_kinds_build()
	test_player()
	test_cockpit()
	test_enemy()
	test_boss()
	test_reset_restores_art_state()
	test_instances_are_isolated()
	models = null
	print("PASS ship art" if failures == 0 else "FAIL ship art: %d" % failures)
	quit(1 if failures > 0 else 0)


func test_all_kinds_build() -> void:
	for kind in ["player", "enemy", "boss", "cockpit"]:
		var ship := make(kind)
		check(ship != null and ship.get_child_count() > 0, kind + " builds a populated node")
		check(ship.has_meta("vesper_art"), kind + " carries its art record")
		check(ship.find_children("*", "MeshInstance3D", true, false).size() > 0, kind + " has meshes")
		ship.free()


func test_player() -> void:
	var fast := make("player")
	var slow := make("player")
	drive(fast, 1.0, true, 0.0, 3.0)
	drive(slow, 0.0, false, 0.0, 3.0)
	check(near(float(prm(fast, "Hull", "evolve")), 1.0), "player evolved hull shows full evolution")
	check(near(float(prm(slow, "Hull", "evolve")), 0.0), "player unevolved hull shows none")
	check(near(evolution(fast), 1.0) and near(evolution(slow), 0.0), "player remembers its evolution")
	check(float(prm(fast, "Hull", "glow")) > float(prm(slow, "Hull", "glow")) + 0.5, "player glow follows throttle and evolution")
	check(float(prm(fast, "Turbines", "spin")) > float(prm(slow, "Turbines", "spin")) + 1.0, "turbines spin with throttle")
	check(near(float(prm(fast, "Canopy", "evolve")), 1.0), "canopy follows evolution")
	var fp: MeshInstance3D = fast.get_node("PlumeL")
	var sp: MeshInstance3D = slow.get_node("PlumeL")
	check(fp.scale.z > sp.scale.z * 3.0, "plume lengthens with throttle")
	check(near(float(prm(fast, "PlumeL", "throttle")), 1.0, 0.01), "plume reads smoothed throttle")
	var fw: Node3D = fast.get_node("WingUpL")
	var sw: Node3D = slow.get_node("WingUpL")
	check(not fw.rotation.is_equal_approx(sw.rotation), "wing sweep differs between throttle settings")
	check(fw.scale.x > 1.05 and near(sw.scale.x, 1.0), "evolved wing widens")
	var fast_evo := evo_pivots(fast)
	var slow_evo := evo_pivots(slow)
	check(fast_evo.size() == 7, "player has seven evolution fronds")
	check(visible_count(fast_evo) == 7, "every frond opens on an evolved player")
	check(visible_count(slow_evo) == 0, "no frond shows on an unevolved player")
	for pv in fast_evo:
		check(near(float(prm(pv, "Mesh", "unfold")), 1.0, 0.05), "frond %s unfolds fully" % pv.name)
	var light: OmniLight3D = fast.get_node("EngineLight")
	check(light.light_color.b > light.light_color.g * 0.9 and light.light_color.r > 0.5, "evolved engine light turns violet")
	# Smoothing: evolution walks at 0.45 per second rather than snapping.
	var walk := make("player")
	drive(walk, 0.5, false, 0.0, 0.1)
	drive(walk, 0.5, true, 0.1, 1.1)
	check(near(evolution(walk), 0.45, 0.03), "evolution advances at 0.45 per second")
	for s in [fast, slow, walk]:
		(s as Node).free()


func test_cockpit() -> void:
	var evolved := make("cockpit")
	var plain := make("cockpit")
	drive(evolved, 1.0, true, 0.0, 3.0)
	drive(plain, 0.2, false, 0.0, 3.0)
	check(screen_ids(evolved) == [0.0, 1.0, 2.0], "cockpit screens keep three distinct roles")
	check(screen_ids(plain) == [0.0, 1.0, 2.0], "a second cockpit keeps its screen roles")
	check(near(float(prm(evolved, "Frame", "evolve")), 1.0), "cockpit frame shows evolution")
	check(near(float(prm(plain, "Frame", "evolve")), 0.0), "plain cockpit frame stays unevolved")
	check(float(prm(evolved, "Frame", "glow")) > float(prm(plain, "Frame", "glow")), "cockpit glow follows throttle")
	for c in evolved.get_children():
		if c.name.begins_with("Screen"):
			check(near(float((c as GeometryInstance3D).get_instance_shader_parameter("evolve")), 1.0), "%s shows evolution" % c.name)
			check(near(float((c as GeometryInstance3D).get_instance_shader_parameter("throttle")), 1.0, 0.01), "%s reads throttle" % c.name)
	var fronds := evo_pivots(evolved)
	check(fronds.size() == 4, "cockpit has four evolution fronds")
	check(visible_count(fronds) == 4, "every cockpit frond opens when evolved")
	check(visible_count(evo_pivots(plain)) == 0, "no cockpit frond shows when unevolved")
	for pv in fronds:
		check(near(float(prm(pv, "Mesh", "unfold")), 1.0, 0.05), "cockpit frond %s unfolds" % pv.name)
	var evolved_light: OmniLight3D = evolved.get_node("DashLight")
	var plain_light: OmniLight3D = plain.get_node("DashLight")
	check(evolved_light.light_energy > plain_light.light_energy, "evolved dash light is brighter")
	evolved.free()
	plain.free()


func test_enemy() -> void:
	var a := make("enemy")
	var b := make("enemy")
	drive(a, 1.0, true, 0.0, 1.0)
	drive(b, 0.0, false, 0.0, 1.0)
	var pa: MeshInstance3D = a.get_node("Plume")
	var pb: MeshInstance3D = b.get_node("Plume")
	check(pa.scale.z > pb.scale.z * 3.0, "enemy plume lengthens with throttle")
	check(near(float(prm(a, "Plume", "throttle")), 1.0), "enemy plume reads throttle")
	check(near(float(prm(b, "Plume", "throttle")), 0.0), "idle enemy plume reads zero")
	check(float(prm(a, "Body", "glow")) > float(prm(b, "Body", "glow")) * 1.2 or float(prm(a, "Body", "glow")) > 1.0,
		"exposed enemy glows brighter")
	var body: MeshInstance3D = a.get_node("Body")
	var first := body.scale
	models.animate_ship(a, 1.0, true, 1.9)
	check(not body.scale.is_equal_approx(first), "enemy body breathes over time")
	check(body.scale.x > 0.95 and body.scale.x < 1.05, "enemy breathing stays subtle")
	a.free()
	b.free()


func test_boss() -> void:
	var boss := make("boss")
	models.animate_ship(boss, 0.7, false, 100.0)
	var vane: Node3D = boss.get_node("VaneL0")
	var folded := vane.rotation.z
	var shut := float(prm(boss, "VaneL0/Mesh", "unfold"))
	check(near(float(prm(boss, "VaneL0/Mesh", "unfold")), 0.0), "boss vanes start folded")
	check(near(absf(folded), 1.25, 0.15), "folded boss vane is hinged flat")
	drive(boss, 0.7, false, 100.0, 104.0)
	var mid := float(prm(boss, "VaneL0/Mesh", "unfold"))
	var mid_angle := vane.rotation.z
	drive(boss, 0.7, false, 104.0, 109.0)
	var open := float(prm(boss, "VaneL0/Mesh", "unfold"))
	check(shut < mid and mid < open, "boss unfurls gradually over eight seconds")
	check(absf(mid_angle - folded) > 0.3 and absf(vane.rotation.z - mid_angle) > 0.3, "boss vanes swing open as they unfurl")
	check(near(float(prm(boss, "VaneL0/Mesh", "unfold")), 1.0, 0.01), "boss vanes end fully open")
	check(boss.get_node("MandibleL").rotation.y != 0.0, "boss mandibles flex")
	var core: Node3D = boss.get_node("Core")
	var peak := 0.0
	var t := 109.0
	for i in 150:
		t += FRAME
		models.animate_ship(boss, 0.7, false, t)
		peak = maxf(peak, core.scale.x)
	check(peak > 1.02, "boss heart beats")
	check(float(prm(boss, "Core/Heart", "beat")) >= 0.0, "boss heart reads a beat")
	var fast := make("boss")
	var slow := make("boss")
	models.animate_ship(fast, 0.0, true, 0.0)
	models.animate_ship(slow, 0.0, false, 0.0)
	models.animate_ship(fast, 0.0, true, 0.25)
	models.animate_ship(slow, 0.0, false, 0.25)
	check(not near(float(prm(fast, "Core/Heart", "beat")), float(prm(slow, "Core/Heart", "beat"))), "evolved boss beats faster")
	for s in [boss, fast, slow]:
		(s as Node).free()


func test_reset_restores_art_state() -> void:
	for kind in ["player", "cockpit"]:
		var ship := make(kind)
		var hull := "Hull" if kind == "player" else "Frame"
		drive(ship, 1.0, true, 0.0, 3.0)
		check(near(evolution(ship), 1.0), kind + " evolved before reset")
		models.reset_ship(ship, false)
		models.animate_ship(ship, 0.0, false, 3.0 + FRAME)
		check(near(evolution(ship), 0.0), kind + " reset drops evolution at once")
		check(near(float(prm(ship, hull, "evolve")), 0.0), kind + " reset reaches the shader")
		models.reset_ship(ship, true)
		models.animate_ship(ship, 0.0, true, 9.0)
		check(near(evolution(ship), 1.0), kind + " reset can start evolved")
		ship.free()
	# A reset also forgets the previous frame time, so a long pause is not read as one huge step.
	var late := make("player")
	drive(late, 1.0, true, 0.0, 1.0)
	models.reset_ship(late, false)
	models.animate_ship(late, 0.0, true, 500.0)
	check(near(evolution(late), 0.0), "first frame after reset does not advance evolution")
	late.free()


func test_instances_are_isolated() -> void:
	for kind in ["player", "enemy", "boss", "cockpit"]:
		var a := make(kind)
		var b := make(kind)
		var meshes_a := a.find_children("*", "MeshInstance3D", true, false)
		var meshes_b := b.find_children("*", "MeshInstance3D", true, false)
		check(meshes_a.size() == meshes_b.size(), kind + " instances share a layout")
		# Instances share meshes and materials, so per-instance state must live elsewhere.
		var shared := true
		for i in meshes_a.size():
			var ma: MeshInstance3D = meshes_a[i]
			var mb: MeshInstance3D = meshes_b[i]
			if ma.mesh != mb.mesh or ma.get_active_material(0) != mb.get_active_material(0):
				shared = false
		check(shared, kind + " instances share meshes and materials")
		check(a != b and a.get_meta("vesper_art") != b.get_meta("vesper_art"), kind + " instances have their own art record")
		var before := snapshot(b)
		drive(a, 1.0, true, 0.0, 3.0)
		check(snapshot(b) == before, kind + ": animating one instance leaves another untouched")
		var after_a := snapshot(a)
		check(after_a != snapshot(b), kind + ": the animated instance differs from the idle one")
		a.free()
		b.free()
	# Driving two players with different values keeps each at its own.
	var x := make("player")
	var y := make("player")
	for i in 60:
		var t := float(i) * FRAME
		models.animate_ship(x, 1.0, true, t)
		models.animate_ship(y, 0.0, false, t)
	check(evolution(x) > 0.2 and evolution(y) == 0.0, "interleaved animation keeps evolution per ship")
	check(float(prm(x, "Hull", "evolve")) > 0.2 and float(prm(y, "Hull", "evolve")) == 0.0, "interleaved animation keeps shader values per ship")
	x.free()
	y.free()


# Everything observable that animation can change: transforms, visibility and shader instance values.
func snapshot(ship: Node3D) -> Array:
	var out := []
	for n in ship.find_children("*", "Node3D", true, false):
		var node := n as Node3D
		out.append([str(ship.get_path_to(node)), node.transform, node.visible])
		if node is GeometryInstance3D:
			var gi := node as GeometryInstance3D
			for p in ["evolve", "glow", "spin", "throttle", "unfold", "beat", "phase", "power", "hurt", "screen_id"]:
				out.append(gi.get_instance_shader_parameter(p))
		if node is OmniLight3D:
			out.append([(node as OmniLight3D).light_energy, (node as OmniLight3D).light_color])
	return out


var started := false


func _process(_delta: float) -> bool:
	if started:
		return false
	started = true
	run()
	return false
