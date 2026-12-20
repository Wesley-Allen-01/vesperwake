extends "res://gameplay/foe.gd"

enum State { ENTER, RECOVER, TELEGRAPH, EXPOSED, STAGGER, DYING }
const LOCK_TIME := 0.4

# Patterns supply the directions for one volley. A salvo repeats the same volley
# from the ship's current position toward the same frozen point.
@abstract class Attack:
	var charge: float
	var speed: float
	var warning: String
	var recovery: float
	var damage: float
	var scale: float
	var volleys := 1
	var interval := 0.0

	func _init(seconds: float, velocity: float, label: String, cooldown: float, hit: float, size: float) -> void:
		charge = seconds
		speed = velocity
		warning = label
		recovery = cooldown
		damage = hit
		scale = size

	func valid() -> bool:
		return charge > LOCK_TIME and speed > 0 and not warning.strip_edges().is_empty() \
			and damage > 0 and scale > 0 and recovery > 0 and volleys > 0 \
			and (volleys == 1 or (interval > 0 and (volleys - 1) * interval < recovery))

	@abstract func directions(origin: Vector3, dir: Vector3, pilot: Node3D, rng: RandomNumberGenerator) -> Array[Vector3]

class Lance extends Attack:
	func _init(seconds: float) -> void:
		super(seconds, 150.0, "Lance charging. Break aside!", 1.1, 0.24, 1.7)
		volleys = 3
		interval = 0.24

	func directions(_origin: Vector3, dir: Vector3, _pilot: Node3D, _rng: RandomNumberGenerator) -> Array[Vector3]:
		return [dir]

class Curtain extends Attack:
	const LANES := 9
	var gap_width: int

	func _init(seconds: float, velocity: float, width: int) -> void:
		super(seconds, velocity, "Spore curtain. Slip through the gap!", 1.4, 0.13, 1.15)
		gap_width = width

	func valid() -> bool:
		return super() and gap_width > 0 and gap_width < LANES

	func directions(origin: Vector3, dir: Vector3, pilot: Node3D, rng: RandomNumberGenerator) -> Array[Vector3]:
		var point := origin + dir * origin.distance_to(pilot.position)
		var right := pilot.basis.x.slide(dir).normalized()
		var gap := rng.randi_range(0, LANES - gap_width)
		var center := (LANES - 1) * 0.5
		var shots: Array[Vector3] = []
		for i in LANES:
			if i >= gap and i < gap + gap_width: continue
			shots.append(origin.direction_to(point + right * (i - center) * 14.0))
		return shots

class Fan extends Attack:
	func _init(seconds: float) -> void:
		super(seconds, 125.0, "Shard fan. Strafe clear!", 1.0, 0.12, 1.0)

	func directions(_origin: Vector3, dir: Vector3, _pilot: Node3D, _rng: RandomNumberGenerator) -> Array[Vector3]:
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT).normalized()
		var shots: Array[Vector3] = []
		for i in range(-2, 3):
			shots.append((dir + side * 0.05 * i).normalized())
		return shots

class Stage:
	var hp: float
	var exposure: float
	var cycle: Array[Attack]

	func _init(plate_hp: float, seconds: float, attacks: Array[Attack]) -> void:
		hp = plate_hp
		exposure = seconds
		cycle = attacks

# Plate HP adds up to total health. A plate's floor is the health of all later plates.
static var stages: Array[Stage] = build_stages()

static func build_stages() -> Array[Stage]:
	var final_lance := Lance.new(1.05)
	return [
		Stage.new(700, 7.5, [Lance.new(1.35), Curtain.new(1.6, 85, 3)]),
		Stage.new(700, 7.0, [Lance.new(1.2), Fan.new(1.1), Curtain.new(1.5, 92, 2)]),
		Stage.new(700, 6.5, [Curtain.new(1.4, 100, 2), final_lance, Fan.new(1.0), final_lance]),
	]

static func valid_stages(plates: Array[Stage] = stages) -> bool:
	if plates.is_empty(): return false
	for plate in plates:
		if not plate or plate.hp <= 0 or plate.exposure <= 0 or plate.cycle.is_empty(): return false
		for entry in plate.cycle:
			if not entry or not entry.valid(): return false
	return true

static func remaining_hp(first: int) -> float:
	var total := 0.0
	for i in range(first, stages.size()):
		total += stages[i].hp
	return total

var state: State = State.ENTER
var timer := 4.5
var stage := 0
var step := 0
var halo: MeshInstance3D
var calm := 0.0
var tick := 0.0

func _init(ship: Node3D, formation: Basis, ring: MeshInstance3D) -> void:
	super(ship, formation, remaining_hp(0), 17.5)
	halo = ring
	halo.visible = false

func transition(next: State, seconds: float) -> void:
	state = next
	timer = seconds
	halo.visible = exposed()

func exposed() -> bool:
	return state == State.EXPOSED

func is_dying() -> bool:
	return state == State.DYING

func aim_locked() -> bool:
	return state == State.TELEGRAPH and timer <= LOCK_TIME

func plate() -> Stage:
	return stages[stage]

# The final volley advances step past the cycle until the plate resets.
# Only read an attack during telegraph selection, tracking or an active salvo.
func attack() -> Attack:
	assert(step >= 0 and step < plate().cycle.size(), "No active attack after the final volley")
	return plate().cycle[step]

func formation_offset(dt: float) -> Vector3:
	calm = move_toward(calm, 1.0 if exposed() else 0.0, dt * 0.9)
	return Vector3(lerpf(46.0, 16.0, calm) * sin(age * 0.34), lerpf(24.0, 8.0, calm) * sin(age * 0.74),
		lerpf(-155.0 + 23.0 * sin(age * 0.43), -124.0, calm))
