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


## Columns of a hull profile row. CHINE exists only in the player's HULL_KEYS; the enemy and boss rows have
## the first four columns, so they must not read CHINE.
enum ProfileColumn { TIME, HALF_WIDTH, TOP_HEIGHT, BOTTOM_DEPTH, CHINE }


class Builder:
	var generator: String
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	func _init(source: String) -> void:
		generator = source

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
	func merge(o: Builder, xf: Transform3D) -> void:
		var base := verts.size()
		var nb := xf.basis.inverse().transposed()
		for k in o.verts.size():
			var p: Vector3 = o.verts[k]
			var n: Vector3 = o.norms[k]
			vtx(xf * p, nb * n, o.uvs[k], o.cols[k])
		var oi: PackedInt32Array = o.idx
		for t in range(0, oi.size(), 3):
			tri(base + oi[t], base + oi[t + 1], base + oi[t + 2])

	## Malformed parts (no triangles or no material) push_error with the generator's name and return null.
	## tests/mesh/mesh_test.gd validates every built ship, carrier and rock, and is the guard against a null here.
	func commit(material: Material) -> ArrayMesh:
		if idx.is_empty() or material == null:
			push_error("%s: a mesh requires triangles and a material" % generator)
			return null
		var mesh := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, material)
		return mesh


static func row_center(r: PackedVector3Array) -> Vector3:
	assert(not r.is_empty(), "Cannot center an empty ring")
	var c := Vector3.ZERO
	for p in r:
		c += p
	return c / float(r.size())


## Core loft. rows: Array of PackedVector3Array, all the same length.
## UV.x = distance along rows (or 0..1 when norm_u), UV.y = arc length around.
static func grid(b: Builder, rows: Array, hint_fn: Callable = Callable(),
		color_fn: Callable = Callable(), norm_u := false) -> void:
	var nr := rows.size()
	if nr < 2:
		push_error("%s: a loft requires at least two rows" % b.generator)
		return
	var first: PackedVector3Array = rows[0]
	var m := first.size()
	if m < 3:
		push_error("%s: a closed loft requires at least three samples per row" % b.generator)
		return
	var cnt := m + 1
	var centers := PackedVector3Array()
	for r: PackedVector3Array in rows:
		if r.size() != m:
			push_error("%s: all loft rows must have the same length" % b.generator)
			return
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
			var jp := (j - 1 + m) % m
			var jn := (j + 1) % m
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


## Find the segment for either a smooth blend or Catmull-Rom interpolation.
static func profile_segment(keys: Array, t: float) -> int:
	var k := 0
	while k < keys.size() - 2 and t > float(keys[k + 1][ProfileColumn.TIME]):
		k += 1
	return k


static func profile_fraction(a: Array, b: Array, t: float) -> float:
	var start := float(a[ProfileColumn.TIME])
	return clampf((t - start) / (float(b[ProfileColumn.TIME]) - start), 0.0, 1.0)


static func profile_value(keys: Array, t: float, field: ProfileColumn) -> float:
	var k := profile_segment(keys, t)
	var a: Array = keys[k]
	var b: Array = keys[k + 1]
	var u := profile_fraction(a, b, t)
	u = u * u * (3.0 - 2.0 * u) * 0.5 + u * 0.5
	return lerpf(float(a[field]), float(b[field]), u)


## A point on a superellipse in the XY plane. Bottom depth is positive.
static func superellipse_point(center: Vector3, w: float, ht: float, hb: float,
		n_top: float, n_bot: float, th: float, chine := 0.0) -> Vector3:
	var c := cos(th)
	var s := sin(th)
	var ne := n_top if s >= 0.0 else n_bot
	var x := signf(c) * pow(absf(c), 2.0 / ne) * w * (1.0 + chine * pow(1.0 - absf(s), 6.0))
	var y := signf(s) * pow(absf(s), 2.0 / ne) * (ht if s >= 0.0 else hb)
	return center + Vector3(x, y, 0.0)


## Chine sharpens a lateral blade edge along the equator.
static func superellipse_ring(center: Vector3, w: float, ht: float, hb: float,
		n_top: float, n_bot: float, count: int, chine := 0.0) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for k in count:
		var th := -PI * 0.5 + TAU * float(k) / float(count)
		pts.append(superellipse_point(center, w, ht, hb, n_top, n_bot, th, chine))
	return pts


class AirfoilSample:
	var x: float
	var top: bool

	func _init(angle: float) -> void:
		x = (1.0 - cos(angle)) * 0.5
		top = angle < PI


static func _airfoil_samples(count: int) -> Array[AirfoilSample]:
	var samples: Array[AirfoilSample] = []
	for k in count:
		samples.append(AirfoilSample.new(TAU * float(k) / float(count)))
	return samples


## Closed airfoil loop: top surface LE->TE then bottom TE->LE, sharp TE.
static func airfoil_ring(le: Vector3, chord_dir: Vector3, up: Vector3, chord: float,
		thick: float, count: int) -> PackedVector3Array:
	return _sample_airfoil(le, chord_dir, up, chord, thick, _airfoil_samples(count))


static func _sample_airfoil(le: Vector3, chord_dir: Vector3, up: Vector3, chord: float,
		thick: float, samples: Array[AirfoilSample]) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for sample in samples:
		var x := sample.x
		var t := thick * 1.3 * sqrt(x) * pow(1.0 - x, 1.1)
		var y := t if sample.top else -t * 0.72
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
## color_fn(span, chord_fraction, top, profile_chord) -> Color.
## Paint follows the authored profile through the compressed closure at the tip.
static func blade(b: Builder, root: Vector3, tip: Vector3, bend: Vector3, chord_root: float,
		chord_tip: float, thick: float, up: Vector3, chord_dir: Vector3,
		color_fn: Callable, stations := 14, count := 18, chord_curve := 0.8) -> void:
	if stations < 1 or count < 3 or not color_fn.is_valid():
		push_error("%s: a blade requires stations, a closed airfoil and a color callback" % b.generator)
		return
	var rows := []
	var profile_chords: Array[float] = []
	var samples := _airfoil_samples(count)
	var ctrl := (root + tip) * 0.5 + bend
	for i in stations + 1:
		var s := float(i) / float(stations)
		var le := bez2(root, ctrl, tip, s)
		var ch := lerpf(chord_root, chord_tip, pow(s, chord_curve))
		profile_chords.append(ch)
		var th := lerpf(thick, thick * 0.3, s)
		if i == stations:
			le += chord_dir * (chord_tip * 0.55)
			ch = 0.002
			th = 0.0004
		rows.append(_sample_airfoil(le, chord_dir, up, ch, th, samples))
	var cf := func(i: int, j: int, _p: Vector3) -> Color:
		var sample := samples[j]
		return color_fn.call(float(i) / float(stations), sample.x, sample.top, profile_chords[i])
	grid(b, rows, Callable(), cf)


class FrondProfile:
	var bend_side: float
	var bend_up: float
	var stations: int
	var samples: int
	var branches: Array[float]
	var branch_angle: float
	var branch_scale: float

	func _init(side_weight: float, up_weight: float, station_count: int, sample_count: int,
			branch_points: Array[float], angle: float, scale: float) -> void:
		bend_side = side_weight
		bend_up = up_weight
		stations = station_count
		samples = sample_count
		branches = branch_points
		branch_angle = angle
		branch_scale = scale


static func frond(b: Builder, start: Vector3, dir: Vector3, n: Vector3, length: float,
		chord: float, depth: int, profile: FrondProfile) -> void:
	var d := dir.normalized()
	var nn := (n - d * n.dot(d)).normalized()
	var cd := nn.cross(d).normalized()
	var cf := func(_span: float, x: float, _top: bool, _chord: float) -> Color:
		return Color(1.0 if (x < 0.12 or x > 0.8) else 0.0, 0, 0, 0)
	var bend := cd * (length * profile.bend_side)
	if profile.bend_up != 0.0:
		bend += nn * (length * profile.bend_up)
	blade(b, start, start + d * length, bend, chord, chord * 0.1, chord * 0.16,
			nn, cd, cf, profile.stations, profile.samples)
	if depth <= 0:
		return
	var side := 1.0
	for fraction in profile.branches:
		var cdir := d.rotated(nn, side * profile.branch_angle)
		frond(b, start + d * (length * fraction), cdir, nn,
				length * profile.branch_scale * (1.0 - fraction * 0.3), chord * 0.6, depth - 1, profile)
		side = -side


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
	grid(b, rows, hint_fn, color_fn, norm_u)


## Tube along a polyline with per-point radii. flatten < 1 makes a blade-like rib.
static func tube(b: Builder, pts: PackedVector3Array, radii: PackedFloat32Array, sides: int,
		color_fn: Callable, flatten := 1.0, norm_u := false,
		ref_up := Vector3.UP) -> void:
	var n := pts.size()
	if n < 2 or radii.size() != n or sides < 3 or not color_fn.is_valid():
		push_error("%s: a tube requires a radius per point, at least two points, three sides and a color callback" % b.generator)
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
	grid(b, rows, Callable(), color_fn, norm_u)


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
