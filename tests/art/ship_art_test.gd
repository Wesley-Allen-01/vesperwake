extends SceneTree
## Ship art contract (WCR-066): every ship kind builds, animates through the factory's public calls,
## shows its evolution, and keeps its state per instance. Two instances of a kind are driven with
## different throttle and evolution values, then checked through transforms, visibility and shader
## instance parameters. A third check proves one instance's animation leaves another untouched.
## It also checks the strict factory and definition-driven binding of attachments and cockpit screens.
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


const Models = preload("res://art/models.gd")
const ShipArt = preload("res://art/ships/ship_art.gd")
const Player = preload("res://art/ships/player_ship.gd")
const Cockpit = preload("res://art/ships/cockpit.gd")
const Mat = preload("res://art/ships/materials.gd")


func make(kind: String) -> Node3D:
	return models.make_ship(Models.ShipKind[kind.to_upper()])


func evolution(ship: Node3D) -> float:
	return models.art_of(ship).ev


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


var pristine := {}


func run() -> void:
	models = load("res://art/models.gd").new()
	# Shared materials are built with the first ship of a kind, so their uniforms are recorded here,
	# before anything animates. A later change to a shared uniform, by any ship, fails the last check.
	for kind in Models.ShipKind.values():
		var ship: Node3D = models.make_ship(kind)
		pristine[kind] = material_state(ship)
		ship.free()
	test_all_kinds_build()
	test_player()
	test_cockpit()
	test_enemy()
	test_boss()
	test_reset_restores_art_state()
	test_instances_are_isolated()
	test_factory_rejects_unknown_kind()
	test_player_attachments_follow_their_definitions()
	test_cockpit_attachments_and_screen_roles()
	test_boss_ignores_unwritten_metadata()
	test_teardown_leaves_no_orphans()
	test_shared_materials_never_changed()
	models = null
	print("PASS ship art" if failures == 0 else "FAIL ship art: %d" % failures)
	quit(1 if failures > 0 else 0)


func test_all_kinds_build() -> void:
	for kind in ["player", "enemy", "boss", "cockpit"]:
		var ship := make(kind)
		check(ship != null and ship.get_child_count() > 0, kind + " builds a populated node")
		check(models.art_of(ship) != null, kind + " carries its art record")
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
	# The mandible angle is lerp(0.05, 0.45, reveal) plus a known oscillation, so it pins the reveal
	# to a true eight seconds: a nine-second reveal would miss the expected angle at 4, 6 and 8 s.
	for sec in [0.0, 2.0, 4.0, 6.0, 8.0, 12.0]:
		var timed := make("boss")
		models.animate_ship(timed, 0.0, false, 50.0)
		models.animate_ship(timed, 0.0, false, 50.0 + sec)
		var reveal := smoothstep(0.0, 8.0, sec)
		var expected := lerpf(0.05, 0.45, reveal) + 0.08 * sin((50.0 + sec) * 1.1)
		check(near(float(timed.get_node("MandibleL").rotation.y), expected, 0.002), "boss mandible follows an 8 s reveal at %.0f s" % sec)
		timed.free()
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
		check(a != b and models.art_of(a) != models.art_of(b), kind + " instances have their own art record")
		var before := snapshot(b)
		var materials_before := material_state(b)
		drive(a, 1.0, true, 0.0, 3.0)
		check(material_state(a) == materials_before, kind + ": animating does not change shared materials")
		check(material_state(b) == materials_before, kind + ": animating one instance leaves the shared materials untouched")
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


# Shared material state: which material each mesh uses and every uniform value on it. Animation
# must write per-instance parameters only, so none of this may change when a ship animates.
func material_state(ship: Node3D) -> Array:
	var out := []
	for n in ship.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			var row := [str(ship.get_path_to(mi)), mat.get_instance_id(), mi.material_override, mi.mesh.get_instance_id()]
			if mat is ShaderMaterial:
				for u in (mat as ShaderMaterial).shader.get_shader_uniform_list():
					row.append([u.name, (mat as ShaderMaterial).get_shader_parameter(u.name)])
			out.append(row)
	return out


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


func test_factory_rejects_unknown_kind() -> void:
	# The factory logs an error line for each rejected kind; that is the loud failure.
	var before := get_root().get_child_count()
	check(models.make_ship(99) == null, "an unknown kind builds nothing")
	check(models.make_ship(-1) == null, "a negative kind builds nothing")
	check(get_root().get_child_count() == before, "a rejected kind adds nothing to the scene")
	var plain := Node3D.new()
	check(models.art_of(plain) == null, "a plain node has no art record")
	plain.free()
	check(models.art_of(null) == null, "no ship has no art record")


func fronds_of(count: int) -> Array[ShipArt.Frond]:
	var all := Player.default_fronds()
	return all.slice(0, count)


func test_player_attachments_follow_their_definitions() -> void:
	var specs := Player.default_fronds()
	var extra := ShipArt.Frond.new("Evo7", "", Vector3(0, 0.2, 1.0), Vector3(0, 0.6, 0.8), Vector3(1, 0, 0), 1.0, 0.2)
	var more := specs.duplicate()
	more.append(extra)
	var added := Player.build(more)
	var art = Player.new(added, more)
	check(art.bind_errors.is_empty(), "a player built and bound with an added frond binds cleanly")
	check(art.fronds.size() == 8, "the added frond is bound")
	art.animate(1.0, true, 0.0)
	check(visible_count(evo_pivots(added)) == 8, "the added frond animates with the rest")
	added.free()
	var fewer := fronds_of(6)
	var removed := Player.build(fewer)
	var art2 = Player.new(removed, fewer)
	check(art2.bind_errors.is_empty() and art2.fronds.size() == 6, "a player built and bound without a frond binds cleanly")
	art2.animate(1.0, true, 0.0)
	check(visible_count(evo_pivots(removed)) == 6, "every remaining frond animates")
	# A binder that expects a frond the builder never made must fail, not skip it.
	var art3 = Player.new(removed, specs)
	check(not art3.bind_errors.is_empty() and "Evo6" in "; ".join(art3.bind_errors), "a missing frond is a bind error naming it")
	removed.free()
	var renamed := Player.build()
	renamed.get_node("WingUpL/Evo1").name = "Frond1"
	var art4 = Player.new(renamed)
	check("WingUpL/Evo1" in "; ".join(art4.bind_errors), "a renamed pivot is a bind error naming it")
	renamed.free()
	var no_mesh := Player.build()
	no_mesh.get_node("Evo6/Mesh").free()
	check(not Player.new(no_mesh).bind_errors.is_empty(), "a frond without its mesh is a bind error")
	no_mesh.free()
	var no_wing := Player.build()
	no_wing.get_node("WingLowR").free()
	check(not Player.new(no_wing).bind_errors.is_empty(), "a missing wing is a bind error")
	no_wing.free()


func test_cockpit_attachments_and_screen_roles() -> void:
	var screens := Cockpit.default_screens()
	var reordered: Array[Cockpit.ScreenSpec] = []
	for i in range(screens.size() - 1, -1, -1):
		reordered.append(screens[i])
	# Move the radar to the far left of the dash as well.
	reordered[reordered.size() - 1] = Cockpit.ScreenSpec.new(Mat.ScreenRole.RADAR, Vector3(-0.5, -0.39, -0.6), 0.6)
	var built := Cockpit.build(reordered)
	var art = Cockpit.new(built, reordered)
	check(art.bind_errors.is_empty(), "a cockpit with reordered screens binds cleanly")
	check(art.screens.size() == 3, "all three screens bind")
	for spec in reordered:
		var screen: GeometryInstance3D = built.get_node(spec.node_name())
		check(int(screen.get_instance_shader_parameter("screen_id")) == int(spec.role), "%s keeps its role id" % spec.node_name())
	var radar: MeshInstance3D = built.get_node("ScreenRadar")
	check(radar.mesh.get_aabb().position.x < -0.4, "the moved radar sits where its spec put it")
	built.free()
	var code := Mat.screen().shader.code
	check(code.find("%SCREEN_") == -1, "no shader role placeholder is left unfilled")
	for role in Mat.ScreenRole.values():
		check(code.find("is_role(screen_id, %d.0)" % role) != -1, "the shader draws role %d" % role)
	# The role id is compared exactly: 0.9 would be read as status by the shader, and an unset id is no role.
	for bad in [0.9, 1.0, -0.2, null, "radar"]:
		var skewed := Cockpit.build()
		(skewed.get_node("ScreenRadar") as GeometryInstance3D).set_instance_shader_parameter("screen_id", bad)
		var skew_art = Cockpit.new(skewed)
		check("ScreenRadar" in "; ".join(skew_art.bind_errors), "a radar screen with id %s is a bind error" % str(bad))
		skewed.free()
	var fresh = load("res://art/models.gd").new()
	var warm: Node3D = fresh.make_ship(Models.ShipKind.COCKPIT)
	check(warm != null, "a sound cockpit passes the factory")
	warm.free()
	((fresh._templates[Models.ShipKind.COCKPIT] as Node3D).get_node("ScreenRadar") as GeometryInstance3D).set_instance_shader_parameter("screen_id", 0.9)
	check(fresh.make_ship(Models.ShipKind.COCKPIT) == null, "the factory rejects a cockpit whose screen id does not equal its role")
	((fresh._templates[Models.ShipKind.COCKPIT] as Node3D).get_node("ScreenRadar") as GeometryInstance3D).set_instance_shader_parameter("screen_id", 0.0)
	((fresh._templates[Models.ShipKind.COCKPIT] as Node3D).get_node("ScreenStatus") as GeometryInstance3D).set_instance_shader_parameter("screen_id", null)
	check(fresh.make_ship(Models.ShipKind.COCKPIT) == null, "the factory rejects a cockpit whose screen id is unset")
	fresh = null
	var dup := Cockpit.build()
	dup.get_node("ScreenStatus").name = "ScreenDiagnostics"
	check("ScreenStatus" in "; ".join(Cockpit.new(dup).bind_errors), "a renamed screen is a bind error")
	dup.free()
	var fronds := Cockpit.default_fronds()
	var extra := fronds.duplicate()
	extra.append(ShipArt.Frond.new("Evo4", "", Vector3(0, 0.1, -0.8), Vector3(0, 0.9, 0.1), Vector3(0, 0, 1), 0.3, 0.05))
	var grown := Cockpit.build(Cockpit.default_screens(), extra)
	var grown_art = Cockpit.new(grown, Cockpit.default_screens(), extra)
	check(grown_art.bind_errors.is_empty() and grown_art.fronds.size() == 5, "a fifth cockpit frond binds")
	grown_art.animate(1.0, true, 0.0)
	check(visible_count(evo_pivots(grown)) == 5, "all five cockpit fronds animate")
	var three: Array[ShipArt.Frond] = extra.slice(0, 3)
	var shortened := Cockpit.build(Cockpit.default_screens(), three)
	var short = Cockpit.new(shortened, Cockpit.default_screens(), three)
	check(short.bind_errors.is_empty() and short.fronds.size() == 3, "a cockpit built and bound with three fronds binds them")
	short.animate(1.0, true, 0.0)
	check(evo_pivots(shortened).size() == 3 and visible_count(evo_pivots(shortened)) == 3, "the shortened cockpit builds and animates three fronds")
	shortened.free()
	var missing := Cockpit.build()
	check(not Cockpit.new(missing, Cockpit.default_screens(), extra).bind_errors.is_empty(), "a cockpit frond the builder never made is a bind error")
	grown.free()
	missing.free()


func test_boss_ignores_unwritten_metadata() -> void:
	# Nothing in the game writes "unfurl" or "hurt", so the art no longer reads them.
	var boss := make("boss")
	boss.set_meta("unfurl", 1.0)
	boss.set_meta("hurt", 1.0)
	models.animate_ship(boss, 0.0, false, 5.0)
	check(near(float(prm(boss, "VaneL0/Mesh", "unfold")), 0.0), "the boss unfurls from its first frame, not from metadata")
	check(prm(boss, "Body", "hurt") == null, "no hurt input is written")
	boss.free()
	var drone := make("enemy")
	drone.set_meta("hurt", 1.0)
	models.animate_ship(drone, 0.5, false, 1.0)
	check(prm(drone, "Body", "hurt") == null, "no enemy hurt input is written")
	drone.free()


func test_teardown_leaves_no_orphans() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var fresh = load("res://art/models.gd").new()
	for kind in Models.ShipKind.values():
		var ship: Node3D = fresh.make_ship(kind)
		fresh.animate_ship(ship, 0.5, true, 1.0)
		fresh.reset_ship(ship, false)
		ship.free()
	fresh = null
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "building, resetting and freeing every kind leaves no orphan nodes")


func test_shared_materials_never_changed() -> void:
	for kind in Models.ShipKind.values():
		var ship: Node3D = models.make_ship(kind)
		check(material_state(ship) == pristine[kind], "%s shared materials still hold their values from before any animation" % Models.ShipKind.find_key(kind))
		ship.free()


var started := false


func _process(_delta: float) -> bool:
	if started:
		return false
	started = true
	run()
	return false
