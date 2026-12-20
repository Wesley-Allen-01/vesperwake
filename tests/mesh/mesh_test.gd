extends SceneTree
## Run: scripts/godot --headless --script res://tests/mesh/mesh_test.gd

const Kit = preload("res://art/ships/mesh_kit.gd")
const Carrier = preload("res://art/cosmos/carrier.gd")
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
	var loft := Kit.Builder.new()
	var far_ring := Kit.superellipse_ring(Vector3(0, 0, 2), 2, 3, 4, 2, 2, 4)
	Kit.grid(loft, [ring, far_ring], true)
	check(loft.verts.size() == 10 and loft.idx.size() == 24, "Closed loft topology")
	check(loft.verts[0] == loft.verts[4] and loft.norms[0] == loft.norms[4]
			and loft.uvs[4].y > loft.uvs[0].y, "Coincident seam with advancing UV")
	var tube := Kit.Builder.new()
	var mask := Color(0.2, 0.4, 0.6, 0.8)
	Kit.tube(tube, PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 2)]),
			PackedFloat32Array([1.0, 0.5]), 8, func(_i, _j, _p): return mask)
	check(tube.verts.size() == 18 and tube.idx.size() == 48, "Tube topology")
	check(is_equal_approx(tube.verts[0].length(), 1.0)
			and is_equal_approx(tube.verts[9].distance_to(Vector3(0, 0, 2)), 0.5)
			and tube.cols[8].is_equal_approx(mask), "Tube radii and seam color")
	var disc := Kit.Builder.new()
	Kit.disc(disc, Transform3D.IDENTITY, 2.0, 8, Color.WHITE)
	check(disc.verts.size() == 9 and disc.idx.size() == 24, "Disc topology")
	check(disc.norms[1] == Vector3.BACK and disc.uvs[0] == Vector2(0.5, 0.5),
			"Disc direction and center UV")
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
