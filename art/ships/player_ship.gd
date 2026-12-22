extends "res://art/ships/ship_art.gd"
## VESPERWAKE hero interceptor: an ivory ceramic swallow.
## Nose -Z, up +Y, 10 units from needle nose (-5) to forked tail tips (+5).
## Silhouette from behind: twin cyan rings, raised V swallow tail, a high
## swept scythe wing over a drooping anhedral under-blade (a layered "W").
const Kit = preload("res://art/ships/mesh_kit.gd")
const Mat = preload("res://art/ships/materials.gd")
const ShipArt = preload("res://art/ships/ship_art.gd")

const Z_NOSE := -5.0
const Z_TAIL := 3.9
const NAC_X := 0.92
const NAC_Y := -0.06
const TURBINE_Z := 3.32

# t, half width, top height, bottom depth, chine sharpness
const HULL_KEYS := [
	[0.00, 0.012, 0.010, 0.010, 0.0],
	[0.06, 0.14, 0.09, 0.08, 0.25],
	[0.16, 0.30, 0.19, 0.16, 0.35],
	[0.28, 0.46, 0.30, 0.24, 0.35],
	[0.38, 0.56, 0.36, 0.30, 0.30],
	[0.50, 0.66, 0.42, 0.34, 0.25],
	[0.62, 0.80, 0.42, 0.36, 0.20],
	[0.74, 0.84, 0.38, 0.36, 0.20],
	[0.86, 0.72, 0.31, 0.32, 0.20],
	[0.96, 0.56, 0.22, 0.26, 0.15],
	[1.00, 0.42, 0.15, 0.20, 0.10],
]

# Wing blades: [root (x for right side), tip offset, bend, chord root, chord tip, thickness, dihedral]
const UP_BLADE := [Vector3(0.62, 0.05, -0.6), Vector3(4.1, 0.2, 3.95), Vector3(0.15, 0.04, -0.75), 2.7, 0.16, 0.13, 0.1]
const LOW_BLADE := [Vector3(0.72, -0.26, 0.45), Vector3(2.9, -0.5, 3.25), Vector3(0.1, -0.05, -0.4), 2.0, 0.12, 0.09, -0.25]


static func _cr(p0: float, p1: float, p2: float, p3: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3)


static func _key(t: float, f: int) -> float:
	var n := HULL_KEYS.size()
	var k := 0
	while k < n - 2 and t > float(HULL_KEYS[k + 1][0]):
		k += 1
	var a: Array = HULL_KEYS[k]
	var b: Array = HULL_KEYS[k + 1]
	var p0: Array = HULL_KEYS[maxi(k - 1, 0)]
	var p3: Array = HULL_KEYS[mini(k + 2, n - 1)]
	var u := clampf((t - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	return _cr(float(p0[f]), float(a[f]), float(b[f]), float(p3[f]), u)


static func _nose_drop(t: float) -> float:
	return -0.07 * pow(1.0 - smoothstep(0.0, 0.32, t), 2.0)


# ------------------------------------------------------------------ hull --
static func _fuselage(b) -> void:
	var rows := []
	var n := 46
	var count := 32
	for i in n + 1:
		var t := pow(float(i) / float(n), 1.15)
		var z := lerpf(Z_NOSE, Z_TAIL, t)
		var w := maxf(_key(t, 1), 0.004)
		var cy := _nose_drop(t)
		var ring := Kit.superellipse_ring(Vector3(0, cy, z), w, maxf(_key(t, 2), 0.004),
			maxf(_key(t, 3), 0.004), 2.3, 3.0, count, maxf(_key(t, 4), 0.0))
		var crest := smoothstep(0.5, 0.62, t) * (1.0 - smoothstep(0.88, 1.0, t)) * 0.11
		if crest > 0.0:
			for k in ring.size():
				var p := ring[k]
				if p.y > cy:
					p.y += crest * pow(maxf(1.0 - absf(p.x) / w * 3.0, 0.0), 2.0)
					ring[k] = p
		rows.append(ring)
	# recessed titanium bulkhead closing the tail
	var last: PackedVector3Array = rows[rows.size() - 1]
	var c0 := Kit.row_center(last)
	for sc in [0.62, 0.02]:
		var cap := PackedVector3Array()
		for p in last:
			var q: Vector3 = c0 + (p - c0) * float(sc)
			q.z = c0.z + (0.03 if float(sc) > 0.1 else -0.05)
			cap.append(q)
		rows.append(cap)
	var hint := func(i: int, _j: int, p: Vector3) -> Vector3:
		if i > n:
			return Vector3(0, 0, 1)
		var r: PackedVector3Array = rows[i]
		return p - Kit.row_center(r)
	var col := func(i: int, j: int, p: Vector3) -> Color:
		if i > n:
			return Color(0, 1, 0, 0)
		var t := clampf((p.z - Z_NOSE) / (Z_TAIL - Z_NOSE), 0.0, 1.0)
		var cy := _nose_drop(t)
		var ht := maxf(_key(t, 2), 0.004)
		var yr := (p.y - cy) / (ht if p.y >= cy else maxf(_key(t, 3), 0.004))
		var g := 0.0
		if t < 0.035 or t > 0.975 or yr < -0.42:
			g = 1.0
		var r := 1.0 if (t > 0.1 and t < 0.84 and yr > 0.0) else 0.0
		var a := clampf(0.5 + (yr - 0.2) * ht * 2.5, 0.0, 1.0)
		var bl := 0.6 if ((j == count / 4 or j == 3 * count / 4) and t > 0.64 and t < 0.94) else 0.0
		return Color(r, g, bl, a)
	Kit.grid(b, rows, true, hint, col)


static func _nacelle(b, s: float) -> void:
	var pr := PackedVector2Array([
		Vector2(0.015, 0.05), Vector2(0.14, 0.18), Vector2(0.25, 0.45), Vector2(0.32, 0.85),
		Vector2(0.36, 1.5), Vector2(0.37, 2.3), Vector2(0.355, 2.9), Vector2(0.33, 3.3),
		Vector2(0.31, 3.5), Vector2(0.315, 3.62), Vector2(0.30, 3.68), Vector2(0.255, 3.66),
		Vector2(0.235, 3.5), Vector2(0.225, TURBINE_Z - 0.02)])
	var col := func(i: int, _j: int, p: Vector3) -> Color:
		var g := 1.0 if (i <= 1 or i >= 7) else 0.0
		var r := 1.0 if (i >= 4 and i <= 7) else 0.0
		var a := clampf(0.5 + (p.z - 2.55) * 2.5, 0.0, 1.0)
		var bl := 0.7 if i >= 11 else 0.0
		return Color(r, g, bl, a)
	Kit.lathe(b, pr, 22, Transform3D(Basis(), Vector3(NAC_X * s, NAC_Y, 0)), col)


static func _keel(b) -> void:
	var rows := []
	var n := 16
	for i in n + 1:
		var u := float(i) / float(n)
		var env := pow(sin(PI * u), 0.5) + 0.01
		var z := lerpf(-1.7, 3.2, u)
		rows.append(Kit.superellipse_ring(Vector3(0, -0.34, z), 0.2 * env, 0.08 * env, 0.1 * env, 2.0, 3.5, 12))
	var col := func(i: int, j: int, _p: Vector3) -> Color:
		return Color(0, 1, 0.9 if (j == 0 and i % 2 == 1 and i > 1 and i < n - 1) else 0.0, 0)
	Kit.grid(b, rows, true, Callable(), col)


static func _plain_blade(b, root: Vector3, tip: Vector3, bend: Vector3, cr: float, ct: float,
		th: float, up: Vector3, stripe: bool) -> void:
	var cf := func(sp: float, x: float, top: bool) -> Color:
		var chord := lerpf(cr, ct, pow(sp, 0.8))
		var g := 1.0 if ((not top and x > 0.3) or x > 0.93 or sp < 0.04) else 0.0
		var a := clampf(0.5 + (x - 0.075) * chord * 2.5, 0.0, 1.0) if stripe else 0.0
		var r := 1.0 if (stripe and top and sp > 0.12 and sp < 0.9) else 0.0
		var bl := 0.8 if (stripe and top and x > 0.86 and x < 0.93 and sp < 0.55) else 0.0
		return Color(r, g, bl, a)
	Kit.blade(b, root, tip, bend, cr, ct, th, up.normalized(), Vector3(0, 0, 1), cf, 16, 18)


static func _canopy(b) -> void:
	var rows := []
	var n := 22
	for i in n + 1:
		var s := float(i) / float(n)
		var e := sin(PI * pow(s, 0.75))
		var z := lerpf(-2.8, -0.55, s)
		rows.append(Kit.superellipse_ring(Vector3(0, 0.25 + 0.03 * s, z),
			0.30 * pow(e, 0.6) * (1.0 - 0.15 * s) + 0.003, 0.40 * pow(e, 0.75) + 0.003, 0.06, 2.2, 2.0, 24))
	Kit.grid(b, rows, true)


static func _sphere(b, pos: Vector3, r: float, color: Color) -> void:
	Kit.lathe(b, Kit.sphere_profile(r, 6), 8, Transform3D(Basis(), pos), func(_i, _j, _p): return color)


# ------------------------------------------------------- evolution fins --
static func _frond(b, start: Vector3, dir: Vector3, n: Vector3, length: float, chord: float, depth: int) -> void:
	var d := dir.normalized()
	var nn := (n - d * n.dot(d)).normalized()
	var cd := nn.cross(d).normalized()
	var cf := func(_sp: float, x: float, _top: bool) -> Color:
		return Color(1.0 if (x < 0.12 or x > 0.8) else 0.0, 0, 0, 0)
	Kit.blade(b, start, start + d * length, cd * (length * 0.12) + nn * (length * 0.05),
		chord, chord * 0.1, chord * 0.16, nn, cd, cf, 8, 10)
	if depth <= 0:
		return
	var sg := 1.0
	for f in [0.3, 0.55, 0.78]:
		var ff := float(f)
		var cdir := d.rotated(nn, sg * 0.75)
		_frond(b, start + d * (length * ff), cdir, nn, length * 0.48 * (1.0 - ff * 0.3), chord * 0.6, depth - 1)
		sg = -sg


static func _add_frond(ship: Node3D, spec: ShipArt.Frond) -> void:
	var b = Kit.Builder.new()
	_frond(b, Vector3.ZERO, spec.direction, spec.normal, spec.length, spec.chord, 2)
	var parent: Node3D = ship if spec.parent.is_empty() else ship.get_node(spec.parent)
	var pv := Kit.pivot(spec.name, parent, spec.position)
	Kit.mesh_node(b.commit(Mat.evo_fin()), "Mesh", pv, false)
	pv.scale = Vector3.ONE * 0.001
	pv.visible = false


# The evolved attachments, in the order they open. The builder places exactly these and the
# binder looks up exactly these, so a frond cannot be added to one and missed by the other.
static func default_fronds() -> Array[ShipArt.Frond]:
	var out: Array[ShipArt.Frond] = []
	var k := 0
	for s in [-1.0, 1.0]:
		var sf := float(s)
		var wing := "WingUpL" if sf < 0.0 else "WingUpR"
		var d1 := Vector3(0.5 * sf, 0.35, 0.8)
		out.append(ShipArt.Frond.new("Evo%d" % k, wing, Vector3(2.0 * sf, 0.12, 2.7), d1, d1.cross(Vector3.UP), 1.9, 0.32))
		var d2 := Vector3(0.8 * sf, 0.5, 0.35)
		out.append(ShipArt.Frond.new("Evo%d" % (k + 1), wing, Vector3(3.6 * sf, 0.2, 3.5), d2, d2.cross(Vector3.UP), 1.3, 0.25))
		var d3 := Vector3(0.35 * sf, -0.5, 0.8)
		out.append(ShipArt.Frond.new("Evo%d" % (k + 2), "", Vector3(NAC_X * sf, -0.38, 2.7), d3, d3.cross(Vector3.UP), 1.3, 0.25))
		k += 3
	out.append(ShipArt.Frond.new("Evo%d" % k, "", Vector3(0, 0.48, 0.9), Vector3(0, 0.6, 0.8), Vector3(1, 0, 0), 2.3, 0.4))
	return out


# ----------------------------------------------------------------- build --
static func build(specs: Array[ShipArt.Frond] = default_fronds()) -> Node3D:
	var ship := Node3D.new()
	ship.name = "Vesper"

	var hb = Kit.Builder.new()
	_fuselage(hb)
	for s in [-1.0, 1.0]:
		var sf := float(s)
		_nacelle(hb, sf)
		# canards
		_plain_blade(hb, Vector3(0.3 * sf, -0.02, -3.0), Vector3(0.95 * sf, 0.03, -2.35), Vector3(0, 0, -0.1),
			0.8, 0.06, 0.05, Vector3(0, 1, 0), false)
		# aft feathers off the nacelles
		_plain_blade(hb, Vector3(1.15 * sf, -0.04, 2.3), Vector3(2.15 * sf, -0.12, 3.95), Vector3(0.1 * sf, 0, -0.15),
			1.1, 0.07, 0.06, Vector3(0, 1, 0), false)
		# swallow tail (V)
		_plain_blade(hb, Vector3(0.32 * sf, 0.18, 2.1), Vector3(0.98 * sf, 1.18, 4.95), Vector3(-0.05 * sf, 0.15, -0.25),
			1.8, 0.07, 0.09, Vector3(-0.83 * sf, 0.56, 0), true)
	_keel(hb)
	var ant := PackedVector3Array([Vector3(0, 0.5, 1.4), Vector3(0, 0.6, 1.8), Vector3(0, 0.66, 2.25)])
	Kit.tube(hb, ant, PackedFloat32Array([0.03, 0.018, 0.004]), 6, func(_i, _j, _p): return Color(0, 1, 0, 0))
	Kit.mesh_node(hb.commit(Mat.hull()), "Hull", ship)

	var cb = Kit.Builder.new()
	_canopy(cb)
	Kit.mesh_node(cb.commit(Mat.canopy()), "Canopy", ship)

	var tb = Kit.Builder.new()
	var bb = Kit.Builder.new()
	for s in [-1.0, 1.0]:
		var sf := float(s)
		Kit.disc(tb, Transform3D(Basis(), Vector3(NAC_X * sf, NAC_Y, TURBINE_Z)), 0.232, 24, Color.WHITE)
		_sphere(bb, Vector3(0.99 * sf, 1.19, 4.93), 0.03, Color.WHITE)
	Kit.mesh_node(tb.commit(Mat.turbine()), "Turbines", ship, false)
	Kit.mesh_node(bb.commit(Mat.beacon(Color(1.0, 0.42, 0.1), 0.7)), "Beacons", ship, false)

	# exhaust plumes: nested halo + core cones, unit length along +Z
	var pb = Kit.Builder.new()
	var halo := PackedVector2Array()
	var core := PackedVector2Array()
	for i in 15:
		var u := float(i) / 14.0
		halo.append(Vector2(0.205 * (1.0 + 0.35 * sin(u * PI * 0.9)) * pow(1.0 - u, 0.75) + 0.002, u))
		core.append(Vector2(0.11 * pow(1.0 - u, 0.5) + 0.002, u * 0.7))
	Kit.lathe(pb, halo, 16, Transform3D(), Callable(), true)
	Kit.lathe(pb, core, 12, Transform3D(), Callable(), true)
	var plume_mesh: ArrayMesh = pb.commit(Mat.plume())
	for s in [-1.0, 1.0]:
		var mi := Kit.mesh_node(plume_mesh, "PlumeL" if float(s) < 0.0 else "PlumeR", ship, false)
		mi.position = Vector3(NAC_X * float(s), NAC_Y, TURBINE_Z + 0.02)

	# articulated wing blades (pivot at the root)
	for s in [-1.0, 1.0]:
		var sf := float(s)
		var side := "L" if sf < 0.0 else "R"
		for spec in [["WingUp", UP_BLADE, true], ["WingLow", LOW_BLADE, false]]:
			var d: Array = spec[1]
			var root: Vector3 = d[0]
			var tip: Vector3 = d[1]
			var bend: Vector3 = d[2]
			var dh: float = d[6]
			var wb = Kit.Builder.new()
			_plain_blade(wb, Vector3.ZERO, Vector3(tip.x * sf, tip.y, tip.z), Vector3(bend.x * sf, bend.y, bend.z),
				d[3], d[4], d[5], Vector3(-sin(dh) * sf, cos(dh), 0), spec[2])
			var pv := Kit.pivot(String(spec[0]) + side, ship, Vector3(root.x * sf, root.y, root.z))
			Kit.mesh_node(wb.commit(Mat.hull()), "Mesh", pv)

	# alien evolution: branching luminous fins, folded away until absorbed
	for spec in specs:
		_add_frond(ship, spec)

	var light := OmniLight3D.new()
	light.name = "EngineLight"
	light.light_color = Color(0.35, 0.85, 1.0)
	light.omni_range = 4.0
	light.light_energy = 1.0
	light.shadow_enabled = false
	light.position = Vector3(0, NAC_Y, 4.3)
	ship.add_child(light)
	return ship


# Typed references into one built ship, plus its animation state. Every node it needs is looked
# up by name here; a missing one is recorded in bind_errors, which the factory refuses.
var hull: GeometryInstance3D
var canopy: GeometryInstance3D
var turbines: GeometryInstance3D
var plumes: Array[MeshInstance3D] = []
var wings_up: Array[Node3D] = []
var wings_low: Array[Node3D] = []
var wing_meshes: Array[GeometryInstance3D] = []
var fronds: Array[ShipArt.Hinged] = []
var light: OmniLight3D


func _init(ship: Node3D, frond_specs: Array[ShipArt.Frond] = default_fronds()) -> void:
	super(ship)
	hull = _geometry("Hull")
	canopy = _geometry("Canopy")
	turbines = _geometry("Turbines")
	light = _light("EngineLight")
	for side in ["L", "R"]:
		plumes.append(_mesh("Plume" + side))
		for wing in ["WingUp", "WingLow"]:
			var pivot := _node3d(wing + side)
			var mesh := _geometry("%s%s/Mesh" % [wing, side])
			(wings_up if wing == "WingUp" else wings_low).append(pivot)
			wing_meshes.append(mesh)
	fronds = _bind_fronds(frond_specs)


func animate(throttle: float, evolved: bool, time: float) -> void:
	_smooth(throttle, evolved, time, 5.0)
	var glow := 0.55 + 0.6 * thr + 0.3 * ev
	hull.set_instance_shader_parameter("evolve", ev)
	hull.set_instance_shader_parameter("glow", glow)
	canopy.set_instance_shader_parameter("evolve", ev)
	turbines.set_instance_shader_parameter("glow", glow)
	turbines.set_instance_shader_parameter("spin", 0.4 + 1.6 * thr)
	turbines.set_instance_shader_parameter("evolve", ev)
	for gi in wing_meshes:
		gi.set_instance_shader_parameter("evolve", ev)
		gi.set_instance_shader_parameter("glow", glow)

	var flick := 1.0 + 0.04 * sin(time * 37.0) + 0.03 * sin(time * 61.0)
	var length := lerpf(0.7, 5.5, thr) * (1.0 + 0.25 * ev) * flick
	var width := 0.8 + 0.35 * thr
	for pm in plumes:
		pm.scale = Vector3(width, width, length)
		pm.set_instance_shader_parameter("throttle", thr)
		pm.set_instance_shader_parameter("evolve", ev)

	# articulated blades: sweep back with throttle, under-blade droops at low speed
	var sweep := lerpf(-0.05, 0.12, thr) + ev * 0.04
	var droop := lerpf(0.14, 0.0, thr) - ev * 0.06
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var u := wings_up[i]
		u.rotation = Vector3(0, -s * sweep, s * (0.02 * ev + 0.01 * sin(time * 1.3 + s)))
		u.scale = Vector3(1.0 + 0.1 * ev, 1.0, 1.0 + 0.05 * ev)
		var l := wings_low[i]
		l.rotation = Vector3(0, -s * sweep * 0.6, -s * droop)

	for i in fronds.size():
		var e := clampf((ev - float(i) * 0.06) / 0.6, 0.0, 1.0)
		var sc := e + sin(e * PI) * 0.15
		var pv := fronds[i].pivot
		pv.visible = e > 0.002
		pv.scale = Vector3.ONE * maxf(sc, 0.001)
		pv.rotation = Vector3(0.04 * sin(time * 2.1 + i), 0, 0.05 * sin(time * 1.7 + i * 1.3)) * e
		if pv.visible:
			var fm := fronds[i].mesh
			fm.set_instance_shader_parameter("unfold", e)
			fm.set_instance_shader_parameter("glow", 0.8 + 0.4 * thr)

	light.light_energy = (0.4 + 2.4 * thr) * flick
	light.light_color = Color(0.35, 0.85, 1.0).lerp(Color(0.6, 0.45, 1.0), ev)
