extends RefCounted
## Bake the flight deck, pressure hulls, hangars and guide lights into one surface.
## Coordinates are in metres. The negative Z end of the runway faces open space.
const PANEL = preload("res://art/cosmos/plates.gdshader")
const TILE = preload("res://art/cosmos/ceramic.png")
const HULL := Color("838d9c")
const STEEL := Color("535f72")
const CHARCOAL := Color("252c3b")
const VOID := Color("121826")
const BONE := Color("c3c2bd")
const OCHRE := Color("c4853b")
const RED := Color("9d372a")
const LAMP := Color(1.0, 0.70, 0.37, 0.28)
const BEACON := Color(0.46, 0.9, 1.0, 0.36)
const NAV := Color(1.0, 0.22, 0.067, 0.0)
var _surface := SurfaceTool.new()
var _rnd := RandomNumberGenerator.new()

func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	var horizontal := absf(n.y) > 0.6
	var side := absf(n.x) > 0.6
	_surface.set_normal(n)
	for v: Vector3 in [a, c, b, a, d, c]:
		var uv := Vector2(v.x, v.z) if horizontal else Vector2(v.z if side else v.x, v.y)
		_surface.set_uv(uv / 13.0)
		_surface.add_vertex(v)

## Tapered rectangular pressure sections have a wide belly and angled armour.
func _slab(at: Vector3, size: Vector3, color: Color, taper := 1.0, rake := 0.0) -> void:
	var h := size * 0.5
	var a := at + Vector3(-h.x,-h.y,-h.z)
	var b := at + Vector3(h.x,-h.y,-h.z)
	var c := at + Vector3(h.x,-h.y,h.z)
	var d := at + Vector3(-h.x,-h.y,h.z)
	var e := at + Vector3(-h.x*taper,h.y,-h.z+rake)
	var f := at + Vector3(h.x*taper,h.y,-h.z+rake)
	var g := at + Vector3(h.x*taper,h.y,h.z)
	var k := at + Vector3(-h.x*taper,h.y,h.z)
	_surface.set_color(color.srgb_to_linear())
	_face(a,b,c,d)
	_face(e,k,g,f)
	_face(a,e,f,b)
	_face(b,f,g,c)
	_face(c,g,k,d)
	_face(d,k,e,a)

func _stripe(x: float, y: float, z: float, width: float, length: float, color: Color) -> void:
	_surface.set_color(color.srgb_to_linear())
	var at := Vector3(x - width * 0.5, y, z - length * 0.5)
	_face(at, at + Vector3.BACK * length, at + Vector3(width, 0, length), at + Vector3.RIGHT * width)

func _runway() -> void:
	_slab(Vector3(0,-15.7,99.5), Vector3(37,14.6,271), STEEL,1.33,2.1)
	_slab(Vector3(0,-9.3,100), Vector3(50,2.8,268), VOID)
	_slab(Vector3(0,-6.4,99.5), Vector3(50,3.8,271), STEEL,0.97)
	_stripe(0,-4.485,99.5,0.65,270.9,VOID)
	for sign_x: float in [-1.0,1.0]:
		_stripe(sign_x * 0.42,-4.475,99.5,0.105,270.9,OCHRE)
		_stripe(sign_x * 5.7,-4.48,99.5,0.105,270.9,BONE)
		_stripe(sign_x * 6.0,-4.48,99.5,0.19,270.9,BONE)
		_stripe(sign_x * 8.2,-4.48,99.5,1.12,270.9,VOID)
		_stripe(sign_x * 8.2,-4.46,99.5,0.59,270.9,CHARCOAL)
		_stripe(sign_x * 11.8,-4.48,99.5,0.15,270.9,OCHRE)
		for i in range(45):
			var z := -33.0 + i * 6.0
			_stripe(sign_x*1.4,-4.47,z,0.09,1.54,BONE)
			_stripe(sign_x*9.25,-4.47,z,0.23,3.0,OCHRE)
			_stripe(sign_x*8.2,-4.43,z,0.16,1.4,BEACON)
			_stripe(sign_x*5.28,-4.47,z,0.64,0.14,BONE)
			_slab(Vector3(sign_x*23.8,-4.28,z),Vector3(1.1,0.46,5.8),CHARCOAL,0.63)
			_slab(Vector3(sign_x*23.8,-4.0,z),Vector3(0.48,0.14,1.5),LAMP)
			if i % 3 == 0:
				_slab(Vector3(sign_x*12.46,-4.30,z),Vector3(0.42,0.48,1.28),CHARCOAL,0.62,0.3)
				_slab(Vector3(sign_x*12.46,-4.04,z),Vector3(0.22,0.1,0.78),LAMP)
		for i in range(5):
			_stripe(sign_x*(2.0+i*0.62),-4.465,-32.0,0.35,3.3,BONE)
	for i in range(5):
		_stripe(0,-4.455,-29.4+i*0.31,10,0.13,BONE)

func _island(x: float, z: float, y: float, size: float) -> void:
	_slab(Vector3(x,y,z),Vector3(size,6,size*1.5),HULL,0.58,2.75)
	for i in range(3):
		var w := size*(1.32-i*0.28)
		var center := Vector3(x,y+3.0+i*2.26,z+1.35*i)
		_slab(center,Vector3(w,.85,w*1.1),STEEL,1.06)
		_slab(center+Vector3.UP*.95,Vector3(w*.84,1.13,w*.84),CHARCOAL,0.79)
		for j in range(11):
			if _rnd.randf() > 0.22:
				_slab(center+Vector3(w*(j-5)*.059,.86,w*.425),Vector3(w*.039,.28,.1),LAMP)
		_slab(center+Vector3.UP*1.67,Vector3(w*.95,.53,w),BONE,.92,.65)
	for i in range(5):
		var height := _rnd.randf_range(2.8,7.1)
		var pole := Vector3(x+_rnd.randf_range(-2.5,2.5),y+9.5+height*.5,z+i-1.7)
		_slab(pole,Vector3(.32,height,.32),STEEL,.29)
		_slab(pole+Vector3.UP*height*.5,Vector3(.11,.12,.11),NAV)
		_slab(pole+Vector3.UP*height*.12,Vector3(1.6,.13,.32),CHARCOAL)

func _hangars() -> void:
	# Port launch bays are open along the full length. A lower starboard sponson
	# leaves the planet and escort flight in view from the cockpit.
	_slab(Vector3(-28,-6,101),Vector3(21,13,268),CHARCOAL,0.83,7)
	_slab(Vector3(-27,2.1,104),Vector3(22,4.2,258),HULL,0.86,4)
	_slab(Vector3(-26,-1.07,104),Vector3(23,2.15,257),VOID)
	for i in range(15):
		var z := -22.0+i*17.6
		_slab(Vector3(-21,-.71,z),Vector3(9,7.46,1.9),STEEL,1.32,0.44)
		_slab(Vector3(-21,3.74,z),Vector3(15,3.27,17.14),HULL,0.86,1.04)
		_slab(Vector3(-21,5.57,z),Vector3(11,.42,16.8),STEEL,.94)
		_slab(Vector3(-20,3.8,z+.85),Vector3(13.26,3.31,1.26),RED,.846,0.35)
		_slab(Vector3(-17,1.04,z+7.58),Vector3(4,1.36,10.4),VOID)
		_slab(Vector3(-15.3,.69,z+7.58),Vector3(1,.27,7.45),LAMP)
		_slab(Vector3(-16.55,-1.2,z),Vector3(.48,3.6,.45),LAMP)
		for j in range(7):
			_slab(Vector3(-14.88,1.78,z+2.78+j*1.7),Vector3(.65,.26,1.1),LAMP if _rnd.randf()>.28 else STEEL)
		for j in range(6):
			var rand_y := _rnd.randf_range(.42,2.17)
			_slab(Vector3(-_rnd.randf_range(20,31),5.55+rand_y*.48,z+_rnd.randf_range(-7,7)),Vector3(_rnd.randf_range(1,6),rand_y,_rnd.randf_range(1,6)),STEEL,.81)
		_slab(Vector3(25.1,-8.1,z), Vector3(7,7.4,16.9),HULL,.75,1.92)
		_slab(Vector3(26.45,-3.8,z),Vector3(3.8,.88,15.37),STEEL,.83)
		_slab(Vector3(26.45,-3.23,z+4.57),Vector3(3.2,.32,1.24),RED)
	_island(-23.6,-14.5,8.2,11.1)
	_island(-29,75,8.1,18.6)
	_island(-26,192,9,13.8)
	for side: float in [-1.0,1.0]:
		for row in range(15):
			var z := -23.6+row*17.82
			_slab(Vector3(side*22,-15,z),Vector3(9,8.7,16.5),STEEL,1.25,-1.1)
			for j in range(8):
				var tint := LAMP if _rnd.randf()>.25 else VOID
				_slab(Vector3(side*27.25,-11.25,z-6.42+j*1.65),Vector3(.65,.37,.87),tint)
		for row in range(3):
			var x := side * (3.75+7.35*row)
			_slab(Vector3(x,-14,236),Vector3(7.2,8.2,10.2),CHARCOAL,.82)
			_slab(Vector3(x,-14,241.19),Vector3(5.4,5.2,.25),BEACON,.8)

func bake() -> MeshInstance3D:
	_rnd.seed = 49293
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_runway()
	_hangars()
	_surface.index()
	var material := ShaderMaterial.new()
	material.shader = PANEL
	material.set_shader_parameter("panels", TILE)
	var hull := MeshInstance3D.new()
	hull.name = "Asterion"
	hull.mesh = _surface.commit()
	hull.material_override = material
	return hull
