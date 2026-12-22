extends SceneTree
## Run: scripts/godot --headless --script res://tests/mesh/mesh_test.gd

const Kit = preload("res://art/ships/mesh_kit.gd")
const Carrier = preload("res://art/cosmos/carrier.gd")
const Enemy = preload("res://art/ships/enemy_ship.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var ring := Kit.superellipse_ring(Vector3.ZERO, 2, 3, 4, 2, 2, 4)
	check(ring.size() == 4 and ring[0].is_equal_approx(Vector3(0, -4, 0))
			and ring[1].is_equal_approx(Vector3(2, 0, 0))
			and ring[2].is_equal_approx(Vector3(0, 3, 0)), "Asymmetric ring and sample order")
	var loft := Kit.Builder.new("loft")
	var far_ring := Kit.superellipse_ring(Vector3(0, 0, 2), 2, 3, 4, 2, 2, 4)
	Kit.grid(loft, [ring, far_ring])
	check(loft.verts.size() == 10 and loft.idx.size() == 24, "Closed loft topology")
	check(loft.verts[0] == loft.verts[4] and loft.norms[0] == loft.norms[4]
			and loft.uvs[4].y > loft.uvs[0].y, "Coincident seam with advancing UV")
	var tube := Kit.Builder.new("tube")
	var mask := Color(0.2, 0.4, 0.6, 0.8)
	Kit.tube(tube, PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 2)]),
			PackedFloat32Array([1.0, 0.5]), 8, func(_i, _j, _p): return mask)
	check(tube.verts.size() == 18 and tube.idx.size() == 48, "Tube topology")
	check(is_equal_approx(tube.verts[0].length(), 1.0)
			and is_equal_approx(tube.verts[9].distance_to(Vector3(0, 0, 2)), 0.5)
			and tube.cols[8].is_equal_approx(mask), "Tube radii and seam color")
	var disc := Kit.Builder.new("disc")
	Kit.disc(disc, Transform3D.IDENTITY, 2.0, 8, Color.WHITE)
	check(disc.verts.size() == 9 and disc.idx.size() == 24, "Disc topology")
	check(disc.norms[1] == Vector3.BACK and disc.uvs[0] == Vector2(0.5, 0.5),
			"Disc direction and center UV")
	check_enemy_armor_follows_hull()
	check_blade_paint_follows_geometry()
	check_incomplete_geometry_is_rejected()
	var material := StandardMaterial3D.new()
	validate(loft.commit(material), "loft", true)
	validate(tube.commit(material), "tube", true)
	validate(disc.commit(material), "disc", true)

	var ships: Array[Node3D] = [
		preload("res://art/ships/player_ship.gd").build(),
		preload("res://art/ships/cockpit.gd").build(),
		preload("res://art/ships/enemy_ship.gd").build(),
		preload("res://art/ships/boss_ship.gd").build(),
	]
	for ship in ships:
		var meshes := ship.find_children("*", "MeshInstance3D", true, false)
		check(not meshes.is_empty(), "%s has meshes" % ship.name)
		for instance: MeshInstance3D in meshes:
			validate(instance.mesh, "%s/%s" % [ship.name, ship.get_path_to(instance)], true)
		ship.free()
	var carrier := Carrier.new().bake()
	validate(carrier.mesh, "carrier", false)
	carrier.free()
	var world := preload("res://art/world.gd").new()
	validate(world._stone(43117), "rock", false)
	world.free()
	quit(1 if failures else 0)


## The armor plates sample the hull's own cross-section, so they stay in contact with it.
func check_enemy_armor_follows_hull() -> void:
	var count := 28
	for t in [0.0, 0.3, 0.55, 0.9, 1.0]:
		var ring := Kit.superellipse_ring(Vector3(0, 0, Enemy._z(t)),
				Kit.profile_value(Enemy.KEYS, t, Kit.ProfileColumn.HALF_WIDTH),
				Kit.profile_value(Enemy.KEYS, t, Kit.ProfileColumn.TOP_HEIGHT),
				Kit.profile_value(Enemy.KEYS, t, Kit.ProfileColumn.BOTTOM_DEPTH), Enemy.N_TOP, Enemy.N_BOT, count)
		for k in count:
			var th := -PI * 0.5 + TAU * float(k) / float(count)
			check(Enemy.body_point(t, th).is_equal_approx(ring[k]), "Armor sample %d at t=%s matches the hull" % [k, t])


## The color callback sees the chord fraction and chord length of the vertex it paints.
func check_blade_paint_follows_geometry() -> void:
	var b := Kit.Builder.new("blade")
	var seen: Array[Vector3] = []
	var stations := 4
	var count := 8
	var paint := func(span: float, x: float, _top: bool, chord: float) -> Color:
		seen.append(Vector3(span, x, chord))
		return Color.WHITE
	Kit.blade(b, Vector3.ZERO, Vector3(0, 0, 10), Vector3.ZERO, 2.0, 1.0, 0.1, Vector3.UP, Vector3.RIGHT,
			paint, stations, count)
	check(seen.size() == b.verts.size() and seen.size() == (stations + 1) * (count + 1), "One paint call per blade vertex")
	for n in seen.size():
		var span := seen[n].x
		if span >= 1.0:
			continue
		check(is_equal_approx(seen[n].z, lerpf(2.0, 1.0, pow(span, 0.8))), "Blade paint chord follows the profile")
		check(absf(b.verts[n].x - seen[n].y * seen[n].z) < 0.0001, "Blade paint chord fraction matches the vertex")


func check_incomplete_geometry_is_rejected() -> void:
	var material := StandardMaterial3D.new()
	var empty := Kit.Builder.new("empty part")
	check(empty.commit(material) == null, "An empty mesh is refused")
	var good := Kit.Builder.new("good part")
	Kit.disc(good, Transform3D.IDENTITY, 1.0, 6, Color.WHITE)
	check(good.commit(null) == null, "A mesh without a material is refused")
	var ring := Kit.superellipse_ring(Vector3.ZERO, 1, 1, 1, 2, 2, 6)
	var short := Kit.superellipse_ring(Vector3.ZERO, 1, 1, 1, 2, 2, 5)
	var bad := Kit.Builder.new("bad part")
	Kit.grid(bad, [ring], Callable())
	Kit.grid(bad, [ring, short])
	Kit.grid(bad, [short.slice(0, 2), short.slice(0, 2)])
	Kit.tube(bad, PackedVector3Array([Vector3.ZERO, Vector3.BACK]), PackedFloat32Array([1.0]), 8, func(_i, _j, _p): return Color.WHITE)
	Kit.tube(bad, PackedVector3Array([Vector3.ZERO, Vector3.BACK]), PackedFloat32Array([1.0, 1.0]), 8, Callable())
	Kit.blade(bad, Vector3.ZERO, Vector3.BACK, Vector3.ZERO, 1.0, 1.0, 0.1, Vector3.UP, Vector3.RIGHT, Callable())
	check(bad.verts.is_empty() and bad.idx.is_empty(), "Malformed loft, tube and blade input adds no geometry")


func validate(mesh: Mesh, label: String, indexed: bool) -> void:
	check(mesh != null and mesh.get_surface_count() == 1, "%s has one surface" % label)
	if mesh == null or mesh.get_surface_count() != 1:
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	check(not vertices.is_empty() and normals.size() == vertices.size(), "%s vertex layout" % label)
	for i in vertices.size():
		var normal := normals[i]
		check(vertices[i].is_finite() and normal.is_finite()
				and is_equal_approx(normal.length(), 1.0), "%s finite unit normals" % label)
	if not indexed:
		return
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check(not indices.is_empty() and indices.size() % 3 == 0, "%s triangle index layout" % label)
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= vertices.size():
			check(false, "%s triangle indices in range" % label)
			continue
		var face := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		check(face.dot(normals[a] + normals[b] + normals[c]) >= -0.0001 * face.length(),
				"%s clockwise winding" % label)
