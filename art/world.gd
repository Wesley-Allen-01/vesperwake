extends Node3D

const Carrier = preload("res://art/cosmos/carrier.gd")
const SKY_SHADER = preload("res://art/cosmos/heavens.gdshader")
const FIRMAMENT = preload("res://art/cosmos/firmament.jpg")
var _obstacles: Array[Dictionary] = []
var _convoy := Node3D.new()
var _rng := RandomNumberGenerator.new()
var _elapsed := 0.0

func _ready() -> void:
	_rng.seed = 43117
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky_material.set_shader_parameter("vault", FIRMAMENT)
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a3b7ef")
	env.ambient_light_energy = 0.48
	env.ambient_light_sky_contribution = 0.18
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_intensity = 0.52
	env.glow_strength = 0.83
	env.glow_hdr_threshold = 1.03
	env.glow_hdr_scale = 1.18
	env.glow_bloom = 0.0
	var cosmos := WorldEnvironment.new()
	cosmos.environment = env
	add_child(cosmos)
	_sun(Vector3(-0.64,0.64,-0.85),Color("ffd299"),2.17,true)
	_sun(Vector3(0.65,0.42,0.66),Color("92d4ff"),1.14,false)
	var carrier := Carrier.new().bake()
	add_child(carrier)
	add_child(_convoy)
	# Distant sister ships use the launch carrier's shared mesh and material.
	for i in range(3):
		var escort := MeshInstance3D.new()
		escort.mesh = carrier.mesh
		escort.material_override = carrier.material_override
		escort.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		escort.position = [Vector3(-3030, 590,-6390),Vector3(-2440,400,-7020),Vector3(-3520,315,-6600)][i]
		escort.rotation.y = 1.12
		escort.scale = Vector3.ONE * (3.0 - 0.64*i)
		_convoy.add_child(escort)
	_carrier_bounds()
	_belt()

func _sun(direction: Vector3, tint: Color, energy: float, shadows: bool) -> void:
	var source := DirectionalLight3D.new()
	source.light_color = tint
	source.light_energy = energy
	source.shadow_enabled = shadows
	source.directional_shadow_max_distance = 92.0
	source.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(source)
	source.look_at(-direction,Vector3.UP)

func _process(delta: float) -> void:
	_elapsed += delta
	_convoy.position = Vector3(sin(_elapsed*0.019)*460, sin(_elapsed*0.062)*21,0)

func get_obstacles() -> Array[Dictionary]:
	return _obstacles

## Carrier parts outside the flight deck box: port hangar block, bridge islands
## and the starboard sponson. All stay at |x| >= 13 so the launch corridor is clear.
func _carrier_bounds() -> void:
	for z in range(-24, 244, 15):
		_obstacles.append({"pos": Vector3(-29, 1, z), "radius": 13.0})
		_obstacles.append({"pos": Vector3(-29, -9, z), "radius": 12.0})
		_obstacles.append({"pos": Vector3(27, -9, z), "radius": 7.0})
	for island in [Vector3(-23.6, 17, -14.5), Vector3(-29, 17, 75), Vector3(-26, 18, 192)]:
		_obstacles.append({"pos": island, "radius": 12.0})

func _stone(seed_value: int) -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 1
	ball.height = 2
	ball.radial_segments = 15
	ball.rings = 9
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.75
	noise.fractal_octaves = 4
	var tri := SurfaceTool.new()
	tri.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertices := ball.get_faces()
	for i in range(0,vertices.size(),3):
		var pts := PackedVector3Array()
		for j in range(3):
			var p := vertices[i+j]
			pts.append(p * (0.96 + noise.get_noise_3dv(p)*0.36) * Vector3(1,0.76,0.88))
		var n := (pts[2]-pts[0]).cross(pts[1]-pts[0]).normalized()
		for v in pts:
			tri.set_normal((n + v*0.57).normalized())
			tri.set_color(Color("605466").lerp(Color("35394a"), clampf(0.46+noise.get_noise_3dv(v*2),0,1)).srgb_to_linear())
			tri.add_vertex(v)
	return tri.commit()

func _belt() -> void:
	var regolith := StandardMaterial3D.new()
	regolith.vertex_color_use_as_albedo = true
	regolith.roughness = 0.91
	for variant in range(4):
		var field := MultiMesh.new()
		field.transform_format = MultiMesh.TRANSFORM_3D
		field.mesh = _stone(456+variant)
		field.instance_count = 165
		for i in range(field.instance_count):
			var theta := _rng.randf_range(-PI,PI)
			var radius := _rng.randf_range(6050,8500) if i >= 25 else _rng.randf_range(1920,5390)
			var pos := Vector3(sin(theta)*radius, 0, -cos(theta)*radius)
			pos.y = pos.x*0.23 + pos.z*0.24 + _rng.randfn(0,375)
			if pos.z < 0 and absf(pos.x) < 1150 and i < 25:
				pos.x += 1350 if pos.x >= 0.0 else -1350
			var size := 4.0 + pow(_rng.randf(),3.7)*85
			if i < 2:
				pos = Vector3((-1 if i == 0 else 1) * (1320+190*variant), -470+130*variant, -2400-550*variant)
				size = 90+variant*15
			var axis := Vector3(_rng.randf(),_rng.randf(),_rng.randf()).normalized()
			var basis := Basis(axis,theta).scaled(Vector3.ONE*size)
			field.set_instance_transform(i,Transform3D(basis,pos))
			if pos.length() < 5750:
				_obstacles.append({"pos": pos, "radius": size*0.93})
		var rocks := MultiMeshInstance3D.new()
		rocks.multimesh = field
		rocks.material_override = regolith
		rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rocks)
