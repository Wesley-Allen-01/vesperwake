extends RefCounted
## VESPERWAKE boss: "the Reliquary", a living cathedral 55 units long.
## Nose -Z, up +Y. A ribbed nave of pointed arches and flying buttresses cages a
## beating incandescent heart; stained-glass membrane vanes unfurl from folded
## to spread; prow mandibles flex; long tendrils trail behind.
## Set ship meta "unfurl" (0..1) to drive the reveal, or it unfurls over 8 s.
## Set ship meta "hurt" (0..1) for a damage flash.
const Kit = preload("res://art/ships/mesh_kit.gd")
const Mat = preload("res://art/ships/materials.gd")

const Z0 := -27.5
const Z1 := 17.0
const CORE_POS := Vector3(0, 6.0, -3.0)
const VANE_Z := [-14.0, -6.0, 2.0, 10.0]

const KEYS := [
	[0.00, 0.05, 0.05, 0.05],
	[0.04, 1.4, 1.2, 1.0],
	[0.12, 3.0, 2.4, 2.0],
	[0.28, 4.4, 3.3, 2.7],
	[0.50, 5.0, 3.6, 3.0],
	[0.72, 4.4, 3.1, 2.7],
	[0.88, 3.0, 2.2, 2.0],
	[1.00, 1.2, 1.0, 1.0],
]


static func _t_at(z: float) -> float:
	return clampf((z - Z0) / (Z1 - Z0), 0.0, 1.0)


static func _nave(b) -> void:
	var rows := []
	var n := 40
	for i in n + 1:
		var t := float(i) / float(n)
		var z := lerpf(Z0, Z1, t)
		rows.append(Kit.superellipse_ring(Vector3(0, 0, z), Kit.profile_value(KEYS, t, Kit.ProfileColumn.HALF_WIDTH), Kit.profile_value(KEYS, t, Kit.ProfileColumn.TOP_HEIGHT), Kit.profile_value(KEYS, t, Kit.ProfileColumn.BOTTOM_DEPTH), 2.6, 2.2, 32, 0.25))
	var last: PackedVector3Array = rows[n]
	var cap := PackedVector3Array()
	var c0 := Kit.row_center(last)
	for p in last:
		var q: Vector3 = c0 + (p - c0) * 0.05
		q.z += 0.6
		cap.append(q)
	rows.append(cap)
	var col := func(i: int, _j: int, p: Vector3) -> Color:
		var t := minf(float(i) / float(n), 1.0)
		return Color(0, 1.0 if p.y > -0.3 * Kit.profile_value(KEYS, t, Kit.ProfileColumn.BOTTOM_DEPTH) else 0.0, 0, 0)
	Kit.grid(b, rows, Callable(), col)


## Glowing pointed-arch lancet window laid on the nave flank.
static func _window(b, s: float, z: float, tier: int) -> void:
	var t := _t_at(z)
	var th := 0.12 + 0.42 * float(tier)
	var c := cos(th)
	var sn := sin(th)
	var w := Kit.profile_value(KEYS, t, Kit.ProfileColumn.HALF_WIDTH)
	var ht := Kit.profile_value(KEYS, t, Kit.ProfileColumn.TOP_HEIGHT)
	var pos := Vector3(s * pow(c, 2.0 / 2.6) * w * (1.0 + 0.25 * pow(1.0 - sn, 6.0)), pow(sn, 2.0 / 2.6) * ht, z)
	var nrm := Vector3(s * c / maxf(w, 0.1), sn / maxf(ht, 0.1), 0).normalized()
	var up := Vector3(0, 1, 0)
	up = (up - nrm * up.dot(nrm)).normalized()
	var fw := Vector3(0, 0, 1)
	pos += nrm * 0.06
	var hw := 0.45
	var shape := PackedVector2Array([Vector2(-hw, 0), Vector2(hw, 0), Vector2(hw, 1.3)])
	for k in 7:
		var a := float(k + 1) / 8.0
		shape.append(Vector2(hw - hw * 2.0 * a, 1.3 + 0.9 * pow(1.0 - absf(2.0 * a - 1.0), 0.6)))
	shape.append(Vector2(-hw, 1.3))
	var col := Color(1, 0.2, 0, 0)
	var center: int = b.vtx(pos + up * 0.9, nrm, Vector2(0.5, 0.5), col)
	var first: int = b.verts.size()
	for p in shape:
		var v: Vector2 = p
		b.vtx(pos + fw * v.x + up * v.y, nrm, v, col)
	for k in shape.size():
		b.tri(center, first + k, first + (k + 1) % shape.size())


static func _rib_half(B: float, Y: float, z: float, s: float, base_y: float) -> PackedVector3Array:
	return Kit.sample_bez3(Vector3(-B * s, base_y, z), Vector3(-B * 1.15 * s, Y * 0.45, z),
		Vector3(-B * 0.55 * s, Y * 0.92, z), Vector3(0, Y, z), 12)


static func _arch(b, B: float, Y: float, z: float, base_y: float, r0: float, r1: float, glow_ends: bool) -> void:
	var left := _rib_half(B, Y, z, 1.0, base_y)
	var right := _rib_half(B, Y, z, -1.0, base_y)
	var pts := PackedVector3Array(left)
	for k in range(right.size() - 2, -1, -1):
		pts.append(right[k])
	var n := pts.size() - 1
	var radii := PackedFloat32Array()
	for i in n + 1:
		var u := absf(float(i) / float(n) * 2.0 - 1.0)
		radii.append(lerpf(r1, r0, u * u))
	var col := func(i: int, _j: int, _p: Vector3) -> Color:
		var u := absf(float(i) / float(n) * 2.0 - 1.0)
		var r := 1.0 if (u < 0.09 or (glow_ends and u > 0.93)) else 0.0
		return Color(r, 1, 0, 0)
	Kit.tube(b, pts, radii, 10, col, 0.5)


static func _ribs(b) -> void:
	for i in 9:
		var z := lerpf(-17.0, 11.0, float(i) / 8.0)
		var t := _t_at(z)
		var h := 1.0 - 0.5 * absf(float(i) - 4.0) / 4.0
		var B := Kit.profile_value(KEYS, t, Kit.ProfileColumn.HALF_WIDTH) + 0.6
		var Y := 7.0 + 7.0 * h
		_arch(b, B, Y, z, -0.5, 1.0, 0.45, true)
		if i % 2 == 1:
			_arch(b, B, -(4.0 + 1.5 * h), z, -0.5, 0.6, 0.3, false)
		if i % 2 == 0:
			for s in [-1.0, 1.0]:
				var sf := float(s)
				var start := Kit.bez3(Vector3(-B * sf, -0.5, z), Vector3(-B * 1.15 * sf, Y * 0.45, z),
					Vector3(-B * 0.55 * sf, Y * 0.92, z), Vector3(0, Y, z), 0.45)
				var foot := Vector3(-(B + 6.0) * sf, -3.5, z)
				var pts := Kit.sample_bez3(start, start + Vector3(-2.0 * sf, 1.5, 0),
					foot + Vector3(1.0 * sf, 4.0, 0), foot, 10)
				var rr := PackedFloat32Array()
				for k in 11:
					rr.append(lerpf(0.3, 0.5, float(k) / 10.0))
				Kit.tube(b, pts, rr, 8, func(_i, _j, _p): return Color(0, 1, 0, 0), 0.6)
				var pin := PackedVector3Array([foot - Vector3(0, 1.0, 0), foot + Vector3(0, 2.0, 0),
					foot + Vector3(0, 4.0 + 3.0 * h, 0), foot + Vector3(0, 6.0 + 4.0 * h, 0)])
				Kit.tube(b, pin, PackedFloat32Array([0.3, 0.6, 0.35, 0.02]), 8,
					func(k, _j, _p): return Color(1.0 if k == 3 else 0.0, 1, 0, 0))


static func _spire(b, base: Vector3, height: float, r: float) -> void:
	var pts := PackedVector3Array()
	var rr := PackedFloat32Array()
	var segments := 6
	for k in segments + 1:
		var u := float(k) / float(segments)
		pts.append(base + Vector3(0, height * u, 0))
		rr.append(r * pow(1.0 - u, 1.4) * (1.0 + 0.25 * sin(u * 18.0)) + 0.02)
	Kit.tube(b, pts, rr, 8, func(k, _j, _p): return Color(1.0 if k >= segments - 1 else 0.0, 1, 0, 0))


static func _tendrils(b) -> void:
	var count := 10
	for k in count:
		var phi := TAU * float(k) / float(count) + 0.3
		var cs := Vector2(cos(phi), sin(phi))
		var base := Vector3(cs.x * 1.4, cs.y * 1.2, 16.0)
		var pts := Kit.sample_bez3(base, base + Vector3(cs.x * 2.5, cs.y * 2.0, 3.0),
			Vector3(cs.x * 3.5, cs.y * 3.0 - 1.0, 23.0), Vector3(cs.x * 2.5, cs.y * 2.5 - 2.0, 27.3), 22)
		var rr := PackedFloat32Array()
		var segments := float(pts.size() - 1)
		for i in pts.size():
			rr.append(0.65 * pow(1.0 - float(i) / segments, 0.7) + 0.03)
		var ph := float(k) / float(count)
		Kit.tube(b, pts, rr, 8, func(i, _j, _p): return Color(0.8 if i % 4 == 3 else 0.0, 0.4, pow(float(i) / segments, 1.2), ph))


static func build() -> Node3D:
	var ship := Node3D.new()
	ship.name = "Reliquary"
	var b = Kit.Builder.new("Reliquary body")
	_nave(b)
	_ribs(b)
	for s in [-1.0, 1.0]:
		for z in range(-19, 14, 3):
			_window(b, float(s), float(z) + 0.5, 0)
			if z > -16 and z < 10:
				_window(b, float(s), float(z) + 0.5, 1)
	for z in [-13.0, -5.0, 3.0, 9.0]:
		var t := _t_at(z)
		var ht := Kit.profile_value(KEYS, t, Kit.ProfileColumn.TOP_HEIGHT)
		_spire(b, Vector3(0, ht - 0.3, z), 12.0 - absf(z) * 0.25, 1.2)
		for s in [-1.0, 1.0]:
			_spire(b, Vector3(1.6 * float(s), ht - 0.6, z), 5.0 - absf(z) * 0.12, 0.5)
	_tendrils(b)
	Kit.mesh_node(b.commit(Mat.bio_boss()), "Body", ship)

	# incandescent heart
	var core_pv := Kit.pivot("Core", ship, CORE_POS)
	var cb = Kit.Builder.new("Reliquary heart")
	var cp := PackedVector2Array()
	for i in 17:
		var a := PI * float(i) / 16.0
		var r := 3.2 * sin(a) * (1.0 + 0.08 * sin(a * 7.0))
		cp.append(Vector2(r, -cos(a) * 3.4))
	Kit.lathe(cb, cp, 24, Transform3D(), Callable(), true)
	Kit.mesh_node(cb.commit(Mat.core()), "Heart", core_pv, false)
	var hb = Kit.Builder.new("Reliquary halo")
	Kit.lathe(hb, Kit.sphere_profile(5.6, 10), 20, Transform3D())
	Kit.mesh_node(hb.commit(Mat.halo()), "Halo", core_pv, false)
	var light := OmniLight3D.new()
	light.name = "CoreLight"
	light.light_color = Color(1.0, 0.5, 0.2)
	light.omni_range = 48.0
	light.light_energy = 4.0
	light.shadow_enabled = false
	core_pv.add_child(light)

	# stained-glass vanes, hinged on the nave shoulders
	for s in [-1.0, 1.0]:
		var sf := float(s)
		var vb = Kit.Builder.new("Reliquary vane")
		var cf := func(sp: float, x: float, _top: bool, _chord: float) -> Color:
			return Color(1.0 if sp > 0.93 else 0.0, 1.0 if (x < 0.05 or x > 0.95 or sp < 0.05) else 0.0, 0, 0)
		Kit.blade(vb, Vector3.ZERO, Vector3(21.0 * sf, 7.0, 6.0), Vector3(1.5 * sf, 3.0, -4.0), 11.0, 1.0, 0.4,
			Vector3(-0.3 * sf, 1.0, 0).normalized(), Vector3(0, 0, 1), cf, 14, 16)
		var vmesh: ArrayMesh = vb.commit(Mat.tracery())
		for k in VANE_Z.size():
			var pv := Kit.pivot("Vane%s%d" % ["L" if sf < 0.0 else "R", k], ship, Vector3(4.6 * sf, 2.2, float(VANE_Z[k])))
			pv.scale = Vector3.ONE * (1.0 - 0.12 * absf(float(k) - 1.5))
			Kit.mesh_node(vmesh, "Mesh", pv)
		# prow mandibles
		var mb = Kit.Builder.new("Reliquary mandible")
		var mf := func(sp: float, x: float, _top: bool, _chord: float) -> Color:
			return Color(1.0 if (x < 0.06 or sp > 0.9) else 0.0, 1, 0, 0)
		Kit.blade(mb, Vector3.ZERO, Vector3(2.2 * sf, 0.3, -5.3), Vector3(1.2 * sf, 0, 0), 2.4, 0.1, 0.4,
			Vector3(0, 1, 0), Vector3(0, 0, 1), mf, 12, 14)
		var mpv := Kit.pivot("Mandible%s" % ("L" if sf < 0.0 else "R"), ship, Vector3(0.8 * sf, 0.0, -22.0))
		Kit.mesh_node(mb.commit(Mat.bio_boss()), "Mesh", mpv)
	return ship


static func bind(ship: Node3D) -> Dictionary:
	var vanes := []
	for side in ["L", "R"]:
		for k in VANE_Z.size():
			vanes.append(ship.get_node("Vane%s%d" % [side, k]))
	return {
		"kind": "boss",
		"body": ship.get_node("Body"),
		"core": ship.get_node("Core"),
		"heart": ship.get_node("Core/Heart"),
		"halo": ship.get_node("Core/Halo"),
		"light": ship.get_node("Core/CoreLight"),
		"vanes": vanes,
		"mandibles": [ship.get_node("MandibleL"), ship.get_node("MandibleR")],
	}


static func animate(ship: Node3D, art: Dictionary, throttle: float, evolved: bool, time: float) -> void:
	if not art.has("t0"):
		art["t0"] = time
	var unf: float
	if ship.has_meta("unfurl"):
		unf = clampf(float(ship.get_meta("unfurl")), 0.0, 1.0)
	else:
		unf = smoothstep(0.0, 8.0, time - float(art["t0"]))
	var hurt := float(ship.get_meta("hurt", 0.0))
	var rate := 1.35 if evolved else 0.85
	var ph := fmod(time * rate, 1.0)
	var beat := exp(-pow(ph / 0.06, 2.0)) + exp(-pow((ph - 1.0) / 0.06, 2.0)) + 0.6 * exp(-pow((ph - 0.22) / 0.07, 2.0))

	var core: Node3D = art["core"]
	core.scale = Vector3.ONE * (1.0 + 0.07 * beat)
	var heart: GeometryInstance3D = art["heart"]
	heart.set_instance_shader_parameter("beat", beat)
	heart.set_instance_shader_parameter("glow", 1.0 + hurt)
	var halo: GeometryInstance3D = art["halo"]
	halo.set_instance_shader_parameter("beat", beat)
	var light: OmniLight3D = art["light"]
	light.light_energy = 2.0 + 6.0 * beat + 4.0 * hurt
	var body: GeometryInstance3D = art["body"]
	body.set_instance_shader_parameter("glow", 0.8 + 0.35 * beat + 0.3 * clampf(throttle, 0.0, 1.0))
	body.set_instance_shader_parameter("hurt", hurt)

	var vanes: Array = art["vanes"]
	var per_side := vanes.size() / 2
	for i in vanes.size():
		var s := -1.0 if i < per_side else 1.0
		var k := i % per_side
		var e := clampf(unf * 1.4 - float(k) * 0.1, 0.0, 1.0)
		e = e * e * (3.0 - 2.0 * e)
		var pv: Node3D = vanes[i]
		var breathe := 0.04 * sin(time * 0.7 + float(k)) + 0.03 * beat
		pv.rotation = Vector3(0, s * lerpf(0.0, -0.2, e), s * (lerpf(-1.25, 0.25, e) + breathe))
		var m: GeometryInstance3D = pv.get_node("Mesh")
		m.set_instance_shader_parameter("unfold", e)
		m.set_instance_shader_parameter("beat", beat)
	var mands: Array = art["mandibles"]
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var mp: Node3D = mands[i]
		mp.rotation = Vector3(0, -s * (lerpf(0.05, 0.45, unf) + 0.08 * sin(time * 1.1)), 0)
		var mm: GeometryInstance3D = mp.get_node("Mesh")
		mm.set_instance_shader_parameter("hurt", hurt)
