extends Node3D

# Short-lived trails and impacts share geometry. All coordinates are inertial.
const ICE = Color(0.27, 0.86, 1.0)
const SOLAR = Color(1.0, 0.32, 0.12)
const BLOOM = Color(0.45, 1.0, 0.72)
var sparks := []
var shapes := {}
var flashes := true
var rng := RandomNumberGenerator.new()

func mesh_for(color: Color, kind: String) -> Mesh:
	var key := color.to_html() + kind
	if shapes.has(key):
		return shapes[key]
	var mesh: PrimitiveMesh
	if kind == "ring":
		mesh = TorusMesh.new()
		mesh.inner_radius = 0.962
		mesh.outer_radius = 1.0
		mesh.rings = 48
		mesh.ring_segments = 4
	else:
		mesh = SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 8
		mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color * 2.4
	mat.albedo_color.a = 1.0
	mat.disable_ambient_light = true
	mesh.material = mat
	shapes[key] = mesh
	return mesh

func particle(color: Color, pos: Vector3, kind := "") -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh_for(color, kind)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.position = pos
	return node

func bolt(pos: Vector3, direction: Vector3, hostile: bool, bonded: bool) -> Node3D:
	var color := SOLAR if hostile else (BLOOM if bonded else ICE)
	var node := particle(color, pos)
	node.basis = Basis.looking_at(direction, Vector3.UP if absf(direction.y) < 0.98 else Vector3.RIGHT)
	node.scale = Vector3(0.55, 0.55, 2.7) if hostile else Vector3(0.105, 0.105, 3.8)
	return node

func burst(pos: Vector3, radius: float, color: Color, big := false) -> void:
	if big and flashes:
		var ring := particle(color, pos, "ring")
		ring.rotation.x = rng.randf_range(0.4, 1.4)
		sparks.append({"node":ring, "v": Vector3.ZERO, "life":0.56, "duration":0.56, "radius":radius * 2.6, "ring":true})
	for i in (24 if big else 6):
		var heading := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var node := particle(color if (i % 3) else Color(1.0,0.85,0.64), pos)
		node.basis = Basis.looking_at(heading, Vector3.UP if absf(heading.y) < 0.98 else Vector3.RIGHT)
		var duration := rng.randf_range(0.36,0.95) if big else rng.randf_range(0.1,0.3)
		sparks.append({"node":node, "v":heading * radius * rng.randf_range(1.0, 4.5), "life":duration,
			"duration":duration, "radius":radius * rng.randf_range(0.025, 0.075), "ring":false})

func step(dt: float) -> void:
	for i in range(sparks.size() - 1, -1, -1):
		var spark: Dictionary = sparks[i]
		spark.life -= dt
		var node: Node3D = spark.node
		if spark.life <= 0.0:
			node.queue_free()
			sparks.remove_at(i)
			continue
		var fraction: float = spark.life / spark.duration
		if spark.ring:
			node.scale = Vector3.ONE * (0.02 + (1.0 - fraction) * spark.radius)
		else:
			node.position += spark.v * dt
			node.scale = Vector3(1, 1, 4.5) * fraction * spark.radius

func clear() -> void:
	for child in get_children():
		child.queue_free()
	sparks.clear()
