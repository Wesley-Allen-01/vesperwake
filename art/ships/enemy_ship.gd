extends RefCounted
## VESPERWAKE invader drone: a biomechanical abyssal cuttlefish.
## Nose (arms) -Z, up +Y, 8 units long. Armoured carapace shingles, a rippling
## lateral fin skirt, coral photophores and sweeping arms, all animated in the
## vertex shader so a whole swarm shares one mesh and one material.
const Kit = preload("res://art/ships/mesh_kit.gd")
const Mat = preload("res://art/ships/materials.gd")

const Z0 := -2.35
const Z1 := 4.0
const N_TOP := 2.2
const N_BOT := 2.6

# t, half width, top height, bottom depth
const KEYS := [
	[0.00, 0.03, 0.03, 0.03],
	[0.03, 0.36, 0.30, 0.26],
	[0.08, 0.50, 0.40, 0.33],
	[0.16, 0.60, 0.47, 0.37],
	[0.23, 0.57, 0.45, 0.36],
	[0.33, 0.95, 0.68, 0.46],
	[0.50, 1.30, 0.80, 0.52],
	[0.70, 1.25, 0.74, 0.48],
	[0.86, 0.95, 0.56, 0.38],
	[0.96, 0.50, 0.30, 0.22],
	[1.00, 0.04, 0.04, 0.04],
]


static func _key(t: float, f: int) -> float:
	var n := KEYS.size()
	var k := 0
	while k < n - 2 and t > float(KEYS[k + 1][0]):
		k += 1
	var a: Array = KEYS[k]
	var b: Array = KEYS[k + 1]
	var u := clampf((t - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u) * 0.5 + u * 0.5
	return lerpf(float(a[f]), float(b[f]), u)


static func _z(t: float) -> float:
	return lerpf(Z0, Z1, t)


## Point on the body surface; th = -PI/2 bottom, 0 right, PI/2 top.
static func body_point(t: float, th: float) -> Vector3:
	var c := cos(th)
	var s := sin(th)
	var ne := N_TOP if s >= 0.0 else N_BOT
	var x := signf(c) * pow(absf(c), 2.0 / ne) * _key(t, 1)
	var y := signf(s) * pow(absf(s), 2.0 / ne) * (_key(t, 2) if s >= 0.0 else _key(t, 3))
	return Vector3(x, y, _z(t))


static func _body(b) -> void:
	var rows := []
	var n := 40
	var count := 28
	for i in n + 1:
		var t := float(i) / float(n)
		rows.append(Kit.superellipse_ring(Vector3(0, 0, _z(t)), _key(t, 1), _key(t, 2), _key(t, 3), N_TOP, N_BOT, count))
	var col := func(i: int, j: int, p: Vector3) -> Color:
		var t := float(i) / float(n)
		var g := 1.0 if p.y > -0.2 * _key(t, 3) else 0.0
		var r := 0.0
		if (j == count / 4 or j == 3 * count / 4) and t > 0.3 and t < 0.9 and i % 2 == 0:
			r = 0.9
		return Color(r, g, 0, 0)
	Kit.grid(b, rows, true, Callable(), col)


static func _plate(b, t0: float, t1: float) -> void:
	var m := 14
	var rows := []
	var outer_rows := []
	var n := 10
	for i in n + 1:
		var u := float(i) / float(n)
		var t := lerpf(t0, t1, u)
		var off := 0.03 + 0.07 * u
		var so := 1.0 + off
		var si := 1.0 + off * 0.3
		var ring := PackedVector3Array()
		for k in m:
			var p := body_point(t, lerpf(0.12 * PI, 0.88 * PI, float(k) / float(m - 1)))
			ring.append(Vector3(p.x * so, p.y * so, p.z))
		for k in m:
			var p := body_point(t, lerpf(0.88 * PI, 0.12 * PI, float(k) / float(m - 1)))
			ring.append(Vector3(p.x * si, p.y * si, p.z))
		outer_rows.append(ring)
	# collapse both ends into a thin rim so the shell is closed
	var first: PackedVector3Array = outer_rows[0]
	var last: PackedVector3Array = outer_rows[n]
	rows.append(_mid_rim(first, m))
	rows.append_array(outer_rows)
	rows.append(_mid_rim(last, m))
	var nr := rows.size()
	var hint := func(i: int, k: int, p: Vector3) -> Vector3:
		if i == 0:
			return Vector3(0, 0, -1)
		if i == nr - 1:
			return Vector3(0, 0, 1)
		var radial := Vector3(p.x, p.y, 0.0)
		return radial if k < m else -radial
	var col := func(i: int, _k: int, _p: Vector3) -> Color:
		return Color(0.7 if i == nr - 2 else 0.0, 1.0, 0, 0)
	Kit.grid(b, rows, true, hint, col)


static func _mid_rim(ring: PackedVector3Array, m: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in ring.size():
		var a := ring[k]
		var o := ring[2 * m - 1 - k]
		out.append((a + o) * 0.5)
	return out


static func _frill(b, s: float) -> void:
	var rows := []
	var n := 24
	var count := 12
	for i in n + 1:
		var u := float(i) / float(n)
		var t := lerpf(0.3, 0.95, u)
		var root := body_point(t, 0.0 if s > 0.0 else PI) * Vector3(0.96, 1, 1)
		var chord := 0.08 + 0.55 * pow(sin(PI * u), 0.7)
		rows.append(Kit.airfoil_ring(root, Vector3(s, 0, 0), Vector3(0, 1, 0), chord, 0.05, count))
	var col := func(_i: int, j: int, _p: Vector3) -> Color:
		var x := (1.0 - cos(TAU * float(j) / float(count))) * 0.5
		return Color(1.0 if x > 0.85 else 0.0, 0.6, x, 0.0)
	Kit.grid(b, rows, true, Callable(), col)


static func _arm(b, pts: PackedVector3Array, r0: float, club: bool, phase: float) -> void:
	var n := pts.size() - 1
	var radii := PackedFloat32Array()
	for i in n + 1:
		var u := float(i) / float(n)
		var r := r0 * pow(1.0 - u, 0.8) + 0.008
		if club:
			r = r0 * pow(1.0 - u, 0.3) * (1.0 + 1.4 * exp(-pow((u - 0.86) / 0.07, 2.0))) + 0.004
		radii.append(r)
	var col := func(i: int, _j: int, _p: Vector3) -> Color:
		var u := float(i) / float(n)
		return Color(0.5 if (i % 3 == 2 and u > 0.15) else 0.0, 0.35, pow(u, 1.3), phase)
	Kit.tube(b, pts, radii, 8, col)


static func build() -> Node3D:
	var ship := Node3D.new()
	ship.name = "Cuttle"
	var b = Kit.Builder.new()
	_body(b)
	for r in [[0.28, 0.45], [0.40, 0.60], [0.55, 0.76], [0.70, 0.92]]:
		_plate(b, float(r[0]), float(r[1]))
	for s in [-1.0, 1.0]:
		var sf := float(s)
		_frill(b, sf)
		# eye with dark slit pupil
		var ex := Transform3D(Basis(Vector3.UP, sf * PI * 0.5), Vector3(0.5 * sf, 0.12, -1.55))
		Kit.lathe(b, Kit.sphere_profile(0.2, 8), 12, ex,
			func(_i, j, _p): return Color(0.0 if (j == 0 or j == 6) else 1.0, 0.2, 0, 0))
		var brow := Kit.sample_bez3(Vector3(0.3 * sf, 0.3, -1.85), Vector3(0.5 * sf, 0.45, -1.8),
			Vector3(0.68 * sf, 0.42, -1.6), Vector3(0.74 * sf, 0.26, -1.42), 8)
		Kit.tube(b, brow, PackedFloat32Array([0.03, 0.06, 0.07, 0.07, 0.06, 0.05, 0.04, 0.03, 0.01]), 6,
			func(_i, _j, _p): return Color(0, 1, 0, 0))
	# arms
	for k in 8:
		var phi := TAU * float(k) / 8.0 + PI / 8.0
		var cs := Vector2(cos(phi), sin(phi))
		var base := Vector3(cs.x * 0.22, cs.y * 0.18, -2.25)
		var pts := Kit.sample_bez3(base, base + Vector3(cs.x * 0.35, cs.y * 0.3, -0.5),
			Vector3(cs.x * 0.28, cs.y * 0.22 - 0.12, -3.2), Vector3(cs.x * 0.5, cs.y * 0.4 - 0.2, -3.85), 14)
		_arm(b, pts, 0.13, false, float(k) / 10.0)
	for s in [-1.0, 1.0]:
		var sf := float(s)
		var base := Vector3(0.12 * sf, -0.12, -2.2)
		var pts := Kit.sample_bez3(base, base + Vector3(0.1 * sf, -0.2, -0.6),
			Vector3(0.45 * sf, -0.3, -3.0), Vector3(0.3 * sf, -0.5, -4.0), 20)
		_arm(b, pts, 0.07, true, 0.85 + 0.1 * sf)
	# dorsal spines
	for k in 5:
		var t := lerpf(0.36, 0.84, float(k) / 4.0)
		var base := body_point(t, PI * 0.5) - Vector3(0, 0.05, 0)
		var tip := base + Vector3(0, 0.45 - 0.05 * float(k), 0.35)
		var pts := PackedVector3Array([base, base.lerp(tip, 0.5) + Vector3(0, 0.03, -0.03), tip])
		Kit.tube(b, pts, PackedFloat32Array([0.08, 0.04, 0.003]), 6,
			func(i, _j, _p): return Color(1.0 if i == 2 else 0.0, 1, 0, 0))
	# biomechanical siphon
	var sp := PackedVector2Array([Vector2(0.30, 3.45), Vector2(0.27, 3.8), Vector2(0.2, 4.0),
		Vector2(0.14, 4.03), Vector2(0.1, 3.92)])
	Kit.lathe(b, sp, 14, Transform3D(), func(i, _j, _p): return Color(1.0 if i >= 3 else 0.0, 0.5, 0, 0))
	var body := Kit.mesh_node(b.commit(Mat.bio()), "Body", ship)

	var pb = Kit.Builder.new()
	var pr := PackedVector2Array()
	for i in 11:
		var u := float(i) / 10.0
		pr.append(Vector2(0.16 * (1.0 + 0.4 * sin(u * PI)) * pow(1.0 - u, 0.7) + 0.002, u))
	Kit.lathe(pb, pr, 12, Transform3D(), Callable(), true)
	var plume := Kit.mesh_node(pb.commit(Mat.plume_bio()), "Plume", ship, false)
	plume.position = Vector3(0, 0, 3.98)
	body.set_instance_shader_parameter("phase", 0.0)
	return ship


static func bind(ship: Node3D) -> Dictionary:
	var ph := randf() * TAU
	var body: GeometryInstance3D = ship.get_node("Body")
	body.set_instance_shader_parameter("phase", ph)
	return {"kind": "enemy", "body": body, "plume": ship.get_node("Plume"), "phase": ph}


static func animate(ship: Node3D, art: Dictionary, throttle: float, evolved: bool, time: float) -> void:
	var ph: float = art["phase"]
	var body: MeshInstance3D = art["body"]
	var breath := sin(time * 1.6 + ph)
	body.scale = Vector3(1.0 + 0.025 * breath, 1.0 + 0.02 * sin(time * 1.6 + ph + 0.5), 1.0 - 0.015 * breath)
	var glow := (0.85 + 0.15 * sin(time * 2.3 + ph)) * (1.5 if evolved else 1.0)
	body.set_instance_shader_parameter("glow", glow)
	body.set_instance_shader_parameter("hurt", float(ship.get_meta("hurt", 0.0)))
	var thr := clampf(throttle, 0.0, 1.0)
	var plume: MeshInstance3D = art["plume"]
	var w := 0.8 + 0.3 * thr
	plume.scale = Vector3(w, w, lerpf(0.5, 3.0, thr) * (1.0 + 0.05 * sin(time * 23.0 + ph)))
	plume.set_instance_shader_parameter("throttle", thr)
