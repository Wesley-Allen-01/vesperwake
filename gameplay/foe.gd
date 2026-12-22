@abstract
extends RefCounted
# Common combat and movement state. The line is created on the first telegraph.
var node: Node3D
var anchor: Basis
var hp: float
var max_hp: float
var radius: float
var age := 0.0
var vel := Vector3.ZERO
var line: MeshInstance3D
var point := Vector3.ZERO
var burst := 0
var burst_t := 0.0

func _init(ship: Node3D, formation: Basis, health: float, hit_radius: float) -> void:
	node = ship
	anchor = formation
	hp = health
	max_hp = health
	radius = hit_radius

static func fan_side(dir: Vector3) -> Vector3:
	return dir.cross(Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT).normalized()

@abstract func formation_offset(dt: float) -> Vector3
@abstract func aim_locked() -> bool
