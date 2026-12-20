extends "res://art/ships/ship_art.gd"
## VESPERWAKE cockpit, built in camera space (eye at origin, looking -Z).
## Parent to the camera at identity; designed for near ~0.05 and vertical FOV ~75.
## The canopy bow and slim struts frame the periphery; the glare shield and
## three MFDs sit in the bottom ~20% of the frame so the centre stays clear.
const Kit = preload("res://art/ships/mesh_kit.gd")
const Mat = preload("res://art/ships/materials.gd")
const ShipArt = preload("res://art/ships/ship_art.gd")

const DASH_C := Vector2(-0.43, -0.86) # (y, z)
const DASH_H := Vector2(0.11, 0.21) # half sizes (y, z)


## One instrument screen: which content it shows, and where it sits in the dash.
class ScreenSpec:
	var role: Mat.ScreenRole
	var position: Vector3
	var yaw: float

	func _init(screen_role: Mat.ScreenRole, pos: Vector3, yaw_angle: float) -> void:
		role = screen_role
		position = pos
		yaw = yaw_angle

	# The node name follows the role, never the position in the list.
	func node_name() -> String:
		return "Screen" + String(Mat.ScreenRole.find_key(role)).capitalize()

	func transform() -> Transform3D:
		return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.567), position)


static func default_screens() -> Array[ScreenSpec]:
	var out: Array[ScreenSpec] = []
	out.append(ScreenSpec.new(Mat.ScreenRole.RADAR, Vector3(0.0, -0.385, -0.60), 0.0))
	out.append(ScreenSpec.new(Mat.ScreenRole.STATUS, Vector3(-0.27, -0.394, -0.594), 0.4))
	out.append(ScreenSpec.new(Mat.ScreenRole.COMMS, Vector3(0.27, -0.394, -0.594), -0.4))
	return out


# Alien growth that creeps along the frame once evolved, in the order it opens.
static func default_fronds() -> Array[ShipArt.Frond]:
	var out: Array[ShipArt.Frond] = []
	var rows := [
		[Vector3(-1.05, -0.05, -0.9), Vector3(0.35, 0.9, 0.15)],
		[Vector3(1.05, -0.05, -0.9), Vector3(-0.35, 0.9, 0.15)],
		[Vector3(-0.6, -0.34, -0.74), Vector3(-0.5, 0.6, -0.2)],
		[Vector3(0.6, -0.34, -0.74), Vector3(0.5, 0.6, -0.2)],
	]
	for k in rows.size():
		out.append(ShipArt.Frond.new("Evo%d" % k, "", rows[k][0], rows[k][1], Vector3(0, 0, 1), 0.32, 0.055))
	return out


static func _bow_pts(rx: float, y0: float, ry: float, z0: float, zt: float, n: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in n + 1:
		var ph := PI * float(i) / float(n)
		pts.append(Vector3(rx * cos(ph), y0 + ry * sin(ph), z0 + zt * sin(ph)))
	return pts


static func _const_radii(n: int, r: float) -> PackedFloat32Array:
	var rr := PackedFloat32Array()
	for i in n:
		rr.append(r)
	return rr


static func _dash(b) -> void:
	var rows := []
	var n := 26
	var count := 20
	for i in n + 1:
		var x := lerpf(-0.95, 0.95, float(i) / float(n))
		var env := pow(maxf(1.0 - pow(absf(x) / 0.95, 8.0), 0.0), 0.25) + 0.002
		var cy := DASH_C.x - 0.12 * x * x
		var cz := DASH_C.y + 0.10 * x * x
		var ring := PackedVector3Array()
		for k in count:
			var a := TAU * float(k) / float(count)
			var c := cos(a)
			var s := sin(a)
			var dz := signf(c) * pow(absf(c), 0.5) * DASH_H.y * env
			var dy := signf(s) * pow(absf(s), 0.5) * DASH_H.x * env
			ring.append(Vector3(x, cy + dy, cz + dz))
		rows.append(ring)
	var col := func(i: int, _j: int, p: Vector3) -> Color:
		var x := lerpf(-0.95, 0.95, float(i) / float(n))
		var cy := DASH_C.x - 0.12 * x * x
		var cz := DASH_C.y + 0.10 * x * x
		var front := p.z > cz + DASH_H.y * 0.3
		var a := clampf(0.5 + (p.y - (cy + DASH_H.x * 0.72)) * 2.5, 0.0, 1.0)
		return Color(1.0 if (front and absf(x) < 0.8) else 0.0, 1.0, 0, a)
	Kit.grid(b, rows, true, Callable(), col)


static func build(screens: Array[ScreenSpec] = default_screens(),
		specs: Array[ShipArt.Frond] = default_fronds()) -> Node3D:
	var root := Node3D.new()
	root.name = "Cockpit"
	var fb = Kit.Builder.new()
	var ti := func(_i, _j, _p): return Color(0, 1, 0, 0)
	var inlay := func(_i, _j, _p): return Color(0, 1, 0.18, 0)

	# canopy bows (front windscreen frame and an aft hoop) with cyan inlays
	var front := _bow_pts(1.15, -0.42, 1.12, -0.95, 0.25, 30)
	Kit.tube(fb, front, _const_radii(front.size(), 0.036), 10, ti, 0.55)
	var inner := PackedVector3Array()
	for p in front:
		inner.append(p * 0.972)
	Kit.tube(fb, inner, _const_radii(inner.size(), 0.003), 5, inlay)
	var aft := _bow_pts(1.08, -0.4, 1.02, -0.22, 0.12, 26)
	Kit.tube(fb, aft, _const_radii(aft.size(), 0.04), 10, ti, 0.55)

	for s in [-1.0, 1.0]:
		var sf := float(s)
		# sills
		var sill := PackedVector3Array([Vector3(1.13 * sf, -0.43, -0.98), Vector3(1.12 * sf, -0.43, -0.3),
			Vector3(1.1 * sf, -0.42, 0.35)])
		Kit.tube(fb, sill, _const_radii(3, 0.045), 8, ti, 0.7)
		# slim struts from glare-shield corners to the bow
		var st := Kit.sample_bez3(Vector3(0.62 * sf, -0.335, -0.74), Vector3(0.78 * sf, -0.2, -0.8),
			Vector3(0.92 * sf, 0.05, -0.82), Vector3(0.985 * sf, 0.165, -0.82), 10)
		Kit.tube(fb, st, _const_radii(st.size(), 0.012), 6, ti)
		# combiner posts
		var post := PackedVector3Array([Vector3(0.155 * sf, -0.33, -0.7), Vector3(0.155 * sf, -0.255, -0.71),
			Vector3(0.155 * sf, -0.185, -0.735)])
		Kit.tube(fb, post, _const_radii(3, 0.006), 5, ti)
	_dash(fb)
	# screen bezels
	for spec in screens:
		Kit.panel(fb, spec.transform().translated_local(Vector3(0, 0, -0.004)), 0.23, 0.135, Color(0, 1, 0, 0))
	Kit.mesh_node(fb.commit(Mat.cockpit_frame()), "Frame", root, false)

	# MFDs: each screen carries its role, which the shader turns into content
	for spec in screens:
		var sb = Kit.Builder.new()
		Kit.panel(sb, spec.transform(), 0.2, 0.11, Color.WHITE)
		var mi := Kit.mesh_node(sb.commit(Mat.screen()), spec.node_name(), root, false)
		mi.set_instance_shader_parameter("screen_id", float(spec.role))

	# HUD combiner and faint canopy glass
	var gb = Kit.Builder.new()
	Kit.panel(gb, Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, -0.255, -0.72)), 0.3, 0.15, Color.WHITE)
	Kit.mesh_node(gb.commit(Mat.glass(0.3)), "Combiner", root, false)
	var cb = Kit.Builder.new()
	Kit.lathe(cb, Kit.sphere_profile(1.3, 12), 24, Transform3D(Basis(), Vector3(0, -0.3, -0.1)))
	Kit.mesh_node(cb.commit(Mat.glass(0.12)), "CanopyGlass", root, false)

	# alien growth that creeps along the frame once evolved
	for spec in specs:
		var eb = Kit.Builder.new()
		_frond(eb, Vector3.ZERO, spec.direction, spec.normal, spec.length, spec.chord, 2)
		var pv := Kit.pivot(spec.name, root, spec.position)
		Kit.mesh_node(eb.commit(Mat.evo_fin()), "Mesh", pv, false)
		pv.scale = Vector3.ONE * 0.001
		pv.visible = false

	var light := OmniLight3D.new()
	light.name = "DashLight"
	light.light_color = Color(0.4, 0.9, 1.0)
	light.omni_range = 1.1
	light.light_energy = 0.35
	light.shadow_enabled = false
	light.position = Vector3(0, -0.3, -0.5)
	root.add_child(light)
	return root


static func _frond(b, start: Vector3, dir: Vector3, n: Vector3, length: float, chord: float, depth: int) -> void:
	var d := dir.normalized()
	var nn := (n - d * n.dot(d)).normalized()
	var cd := nn.cross(d).normalized()
	var cf := func(_sp: float, x: float, _top: bool) -> Color:
		return Color(1.0 if (x < 0.12 or x > 0.8) else 0.0, 0, 0, 0)
	Kit.blade(b, start, start + d * length, cd * (length * 0.15), chord, chord * 0.1, chord * 0.16, nn, cd, cf, 7, 8)
	if depth <= 0:
		return
	var sg := 1.0
	for f in [0.35, 0.6, 0.8]:
		var ff := float(f)
		_frond(b, start + d * (length * ff), d.rotated(nn, sg * 0.7), nn, length * 0.5 * (1.0 - ff * 0.3), chord * 0.6, depth - 1)
		sg = -sg


# Typed references into one built cockpit, plus its animation state.
var frame: GeometryInstance3D
var screens: Array[GeometryInstance3D] = []
var fronds: Array[ShipArt.Hinged] = []
var light: OmniLight3D


func _init(cockpit: Node3D, screen_specs: Array[ScreenSpec] = default_screens(),
		frond_specs: Array[ShipArt.Frond] = default_fronds()) -> void:
	super(cockpit)
	frame = _geometry("Frame")
	light = _light("DashLight")
	for spec in screen_specs:
		var screen := _geometry(spec.node_name())
		if screen == null:
			continue
		# The shader picks content by this exact value, so it must equal the authored role.
		var id = screen.get_instance_shader_parameter("screen_id")
		if typeof(id) != TYPE_FLOAT or float(id) != float(spec.role):
			bind_errors.append("screen '%s' has screen_id %s, expected %d" % [spec.node_name(), str(id), spec.role])
			continue
		screens.append(screen)
	fronds = _bind_fronds(frond_specs)


func animate(throttle: float, evolved: bool, time: float) -> void:
	_smooth(throttle, evolved, time, 6.0)
	frame.set_instance_shader_parameter("evolve", ev)
	frame.set_instance_shader_parameter("glow", 0.5 + 0.3 * thr)
	var power := 0.96 + 0.04 * sin(time * 50.0) * sin(time * 3.1)
	for g in screens:
		g.set_instance_shader_parameter("throttle", thr)
		g.set_instance_shader_parameter("evolve", ev)
		g.set_instance_shader_parameter("power", power)
	for i in fronds.size():
		var e := clampf((ev - float(i) * 0.08) / 0.6, 0.0, 1.0)
		var pv := fronds[i].pivot
		pv.visible = e > 0.002
		pv.scale = Vector3.ONE * maxf(e + sin(e * PI) * 0.12, 0.001)
		if pv.visible:
			var fm := fronds[i].mesh
			fm.set_instance_shader_parameter("unfold", e)
			fm.set_instance_shader_parameter("glow", 0.45)
	light.light_energy = 0.3 + 0.15 * thr + 0.25 * ev
	light.light_color = Color(0.4, 0.9, 1.0).lerp(Color(0.65, 0.5, 1.0), ev)
