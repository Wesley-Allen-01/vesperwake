extends "res://gameplay/foe.gd"

enum State { IDLE, AIM }
const BOLT_SPEED := 112.0
const LOCK_TIME := 0.34
# Wave two gives these formation slots special attacks. Other fighters fire single bolts.
const DOUBLE_SHOT_SLOT := 0
const FAN_SLOT := 1

var state: State = State.IDLE
var timer: float
var index: int
var react := 1.5
var slide := Vector3.ZERO

func _init(ship: Node3D, formation: Basis, wave: int, slot: int) -> void:
	super(ship, formation, 30.0 if wave == 1 else 44.0, 4.6)
	index = slot
	timer = 2.4 + slot * 0.9

func aim_locked() -> bool:
	return state == State.AIM and timer <= LOCK_TIME

func formation_offset(_dt: float) -> Vector3:
	var a := age * 0.49 + index * 2.09
	return Vector3(58 * sin(a) + (index - 1) * 19, 26 * cos(a * 1.37), -113.0 - 31 * sin(a * 1.32))

# Break away when the player's guns settle on this fighter.
func evade(dt: float, pilot: Node3D, aim: Vector3, separation: float, rng: RandomNumberGenerator) -> Vector3:
	react -= dt
	if react <= 0.0 and separation < 320.0 and aim.angle_to(node.position - pilot.position) < 0.06:
		react = rng.randf_range(1.6, 2.4)
		if rng.randf() < 0.65:
			var sideways := pilot.basis.x * (1.0 if rng.randf() < 0.5 else -1.0) + pilot.basis.y * rng.randf_range(-0.6, 0.6)
			slide = sideways.normalized() * 78.0
	slide = slide.move_toward(Vector3.ZERO, dt * 150.0)
	return slide
