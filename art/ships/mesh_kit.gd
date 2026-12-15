extends RefCounted
## VESPERWAKE procedural mesh kit. Original code, no external assets.
##
## Every surface is a grid of rings (a loft). Normals are computed from the
## geometry and oriented by an outward hint, and triangle winding is fixed
## automatically against those normals, so Godot's clockwise front faces are
## always correct even for mirrored parts.
##
## Vertex colour channels are material masks (see materials.gd):
##   hull shader: r = orange livery, g = titanium, b = cyan emissive
##   bio shader:  r = glow, g = shell, b = sway weight, a = sway phase


class Builder:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	func vtx(p: Vector3, n: Vector3, uv: Vector2, c: Color) -> int:
		verts.append(p)
		norms.append(n.normalized() if n.length_squared() > 1e-14 else Vector3.UP)
		uvs.append(uv)
		cols.append(c)
		return verts.size() - 1

	func tri(a: int, b: int, c: int) -> void:
		var pa := verts[a]
		var fn := (verts[c] - pa).cross(verts[b] - pa)
		if fn.length_squared() < 1e-18:
			return
		var hint := norms[a] + norms[b] + norms[c]
		if fn.dot(hint) >= 0.0:
			idx.append(a); idx.append(b); idx.append(c)
		else:
			idx.append(a); idx.append(c); idx.append(b)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, c)
		tri(a, c, d)

	## Append another builder through a transform (mirroring is safe).
	func merge(o, xf: Transform3D) -> void:
		var base := verts.size()
		var nb := xf.basis.inverse().transposed()
		for k in o.verts.size():
			var p: Vector3 = o.verts[k]
			var n: Vector3 = o.norms[k]
			vtx(xf * p, nb * n, o.uvs[k], o.cols[k])
		var oi: PackedInt32Array = o.idx
		for t in range(0, oi.size(), 3):
			tri(base + oi[t], base + oi[t + 1], base + oi[t + 2])

	func commit(material: Material = null) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		if idx.is_empty():
			return mesh
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if material:
			mesh.surface_set_material(0, material)
		return mesh


static func row_center(r: PackedVector3Array) -> Vector3:
	var c := Vector3.ZERO
	for p in r:
		c += p
	return c / maxf(float(r.size()), 1.0)


## Core loft. rows: Array of PackedVector3Array, all the same length.
## UV.x = distance along rows (or 0..1 when norm_u), UV.y = arc length around.
static func grid(b, rows: Array, closed: bool, hint_fn: Callable = Callable(),
		color_fn: Callable = Callable(), norm_u := false) -> void:
	var nr := rows.size()
	if nr < 2:
		return
	var first: PackedVector3Array = rows[0]
	var m := first.size()
	var cnt := m + 1 if closed else m
	var centers := PackedVector3Array()
	for r in rows:
		centers.append(row_center(r))
	var uacc := PackedFloat32Array()
	uacc.resize(nr)
	var su := 0.0
	for i in nr:
		if i > 0:
			su += centers[i].distance_to(centers[i - 1])
		uacc[i] = su
	if norm_u and su > 0.0:
		for i in nr:
			uacc[i] /= su
	var base: int = b.verts.size()
	for i in nr:
		var r: PackedVector3Array = rows[i]
		var rp: PackedVector3Array = rows[maxi(i - 1, 0)]
		var rn: PackedVector3Array = rows[mini(i + 1, nr - 1)]
		var spine := centers[mini(i + 1, nr - 1)] - centers[maxi(i - 1, 0)]
		var end_dir := Vector3.ZERO
		if i == 0:
			end_dir = -spine
		elif i == nr - 1:
			end_dir = spine
		var sv := 0.0
		for k in cnt:
			var j := k % m
			if k > 0:
				sv += r[j].distance_to(r[(k - 1) % m])
			var jp: int
			var jn: int
			if closed:
				jp = (j - 1 + m) % m
				jn = (j + 1) % m
			else:
				jp = maxi(j - 1, 0)
				jn = mini(j + 1, m - 1)
			var p := r[j]
			var n := (rn[j] - rp[j]).cross(r[jn] - r[jp])
			var h: Vector3
			if hint_fn.is_valid():
				h = hint_fn.call(i, j, p)
			else:
				h = p - centers[i]
			if h.length_squared() < 1e-12:
				h = end_dir
			if n.length_squared() < 1e-12:
				n = h
			elif n.dot(h) < 0.0:
				n = -n
			var c := Color(0, 0, 0, 0)
			if color_fn.is_valid():
				c = color_fn.call(i, j, p)
			b.vtx(p, n, Vector2(uacc[i], sv), c)
	for i in nr - 1:
		for k in cnt - 1:
			var a := base + i * cnt + k
			var d := base + (i + 1) * cnt + k
			b.quad(a, d, d + 1, a + 1)


## Superellipse cross-section in the XY plane. hb is a positive magnitude.
## chine > 0 sharpens a lateral blade edge along the equator.
static func superellipse_ring(center: Vector3, w: float, ht: float, hb: float,
		n_top: float, n_bot: float, count: int, chine := 0.0) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for k in count:
		var th := -PI * 0.5 + TAU * float(k) / float(count)
		var c := cos(th)
		var s := sin(th)
		var ne := n_top if s >= 0.0 else n_bot
		var x := signf(c) * pow(absf(c), 2.0 / ne) * w * (1.0 + chine * pow(1.0 - absf(s), 6.0))
		var y := signf(s) * pow(absf(s), 2.0 / ne) * (ht if s >= 0.0 else hb)
		pts.append(center + Vector3(x, y, 0.0))
	return pts


## Closed airfoil loop: top surface LE->TE then bottom TE->LE, sharp TE.
static func airfoil_ring(le: Vector3, chord_dir: Vector3, up: Vector3, chord: float,
		thick: float, count: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for k in count:
		var a := TAU * float(k) / float(count)
		var x := (1.0 - cos(a)) * 0.5
		var t := thick * 1.3 * sqrt(x) * pow(1.0 - x, 1.1)
		var y := t if a < PI else -t * 0.72
		pts.append(le + chord_dir * (x * chord) + up * y)
	return pts


static func bez2(a: Vector3, c: Vector3, b: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * (u * u) + c * (2.0 * u * t) + b * (t * t)


static func bez3(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * (u * u * u) + b * (3.0 * u * u * t) + c * (3.0 * u * t * t) + d * (t * t * t)


static func sample_bez3(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in n + 1:
		pts.append(bez3(a, b, c, d, float(i) / float(n)))
	return pts


## Swept blade with a curved (bend) leading edge and a pointed tip.
## color_fn(s: span 0..1, x: chord 0..1, top: bool) -> Color
static func blade(b, root: Vector3, tip: Vector3, bend: Vector3, chord_root: float,
		chord_tip: float, thick: float, up: Vector3, chord_dir: Vector3,
		color_fn: Callable = Callable(), stations := 14, count := 18, chord_curve := 0.8) -> void:
	var rows := []
	var ctrl := (root + tip) * 0.5 + bend
	for i in stations + 1:
		var s := float(i) / float(stations)
		var le := bez2(root, ctrl, tip, s)
		var ch := lerpf(chord_root, chord_tip, pow(s, chord_curve))
		var th := lerpf(thick, thick * 0.3, s)
		if i == stations:
			le += chord_dir * (chord_tip * 0.55)
			ch = 0.002
			th = 0.0004
		rows.append(airfoil_ring(le, chord_dir, up, ch, th, count))
	var cf := Callable()
	if color_fn.is_valid():
		cf = func(i: int, j: int, _p: Vector3) -> Color:
			var a := TAU * float(j) / float(count)
			return color_fn.call(float(i) / float(stations), (1.0 - cos(a)) * 0.5, a < PI)
	grid(b, rows, true, Callable(), cf)


## Surface of revolution around local +Z. profile: Vector2(radius, z).
static func lathe(b, profile: PackedVector2Array, sides: int, xf: Transform3D,
		color_fn: Callable = Callable(), norm_u := false) -> void:
	var rows := []
	var hints := []
	var np := profile.size()
	for i in np:
		var pr := profile[i]
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU * float(k) / float(sides)
			ring.append(xf * Vector3(cos(a) * pr.x, sin(a) * pr.x, pr.y))
		rows.append(ring)
		var t := profile[mini(i + 1, np - 1)] - profile[maxi(i - 1, 0)]
		hints.append(Vector2(t.y, -t.x))
	var basis := xf.basis
	var hint_fn := func(i: int, j: int, _p: Vector3) -> Vector3:
		var a := TAU * float(j) / float(sides)
		var h: Vector2 = hints[i]
		return basis * Vector3(cos(a) * h.x, sin(a) * h.x, h.y)
	grid(b, rows, true, hint_fn, color_fn, norm_u)


## Tube along a polyline with per-point radii. flatten < 1 makes a blade-like rib.
static func tube(b, pts: PackedVector3Array, radii: PackedFloat32Array, sides: int,
		color_fn: Callable = Callable(), flatten := 1.0, norm_u := false,
		ref_up := Vector3.UP) -> void:
	var n := pts.size()
	if n < 2:
		return
	var rows := []
	var t0 := (pts[1] - pts[0]).normalized()
	var ref := ref_up if absf(t0.dot(ref_up)) < 0.95 else Vector3.RIGHT
	var nrm := t0.cross(ref).normalized()
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		nrm = (nrm - t * nrm.dot(t)).normalized()
		var bin := t.cross(nrm)
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU * float(k) / float(sides)
			ring.append(pts[i] + (nrm * (cos(a) * flatten) + bin * sin(a)) * radii[i])
		rows.append(ring)
	grid(b, rows, true, Callable(), color_fn, norm_u)


## Flat disc in local XY facing +Z, polar UVs (0.5, 0.5 = centre).
static func disc(b, xf: Transform3D, radius: float, sides: int, color: Color) -> void:
	var n := xf.basis * Vector3(0, 0, 1)
	var c: int = b.vtx(xf * Vector3.ZERO, n, Vector2(0.5, 0.5), color)
	var first: int = b.verts.size()
	for k in sides:
		var a := TAU * float(k) / float(sides)
		var d := Vector2(cos(a), sin(a))
		b.vtx(xf * Vector3(d.x * radius, d.y * radius, 0.0), n, Vector2(0.5, 0.5) + d * 0.5, color)
	for k in sides:
		b.tri(c, first + k, first + (k + 1) % sides)


## Flat rectangle in local XY facing +Z, UV 0..1.
static func panel(b, xf: Transform3D, w: float, h: float, color: Color) -> void:
	var n := xf.basis * Vector3(0, 0, 1)
	var a: int = b.vtx(xf * Vector3(-w * 0.5, -h * 0.5, 0), n, Vector2(0, 1), color)
	b.vtx(xf * Vector3(w * 0.5, -h * 0.5, 0), n, Vector2(1, 1), color)
	b.vtx(xf * Vector3(w * 0.5, h * 0.5, 0), n, Vector2(1, 0), color)
	b.vtx(xf * Vector3(-w * 0.5, h * 0.5, 0), n, Vector2(0, 0), color)
	b.quad(a, a + 1, a + 2, a + 3)


## Sphere-like lathe profile (radius r, from -r to +r on Z).
static func sphere_profile(r: float, steps := 10, squash := 1.0) -> PackedVector2Array:
	var pr := PackedVector2Array()
	for i in steps + 1:
		var a := PI * float(i) / float(steps)
		pr.append(Vector2(sin(a) * r, -cos(a) * r * squash))
	return pr


static func mesh_node(mesh: Mesh, node_name: String, parent: Node, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func pivot(node_name: String, parent: Node, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n
