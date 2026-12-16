extends RefCounted
# Flight state and stepping. Needs no scene tree: step() moves any Node3D passed in.

const Power = preload("res://gameplay/power.gd")
const Tuning = preload("res://gameplay/flight_tuning.gd")

signal boost_started

# One step's worth of pilot input.
class Command:
	var steer := Vector2.ZERO          # already combined pad, mouse and sensitivity; limited to length 1
	var roll := 0.0
	var move := Vector3.ZERO           # x strafe, y lift, z (negative = ahead); limited to length 1
	var boost := false
	var cruise := false                # drift forward at cruise speed when idle
	var launch_time := INF             # seconds since launch, for the launch ease
	var shield_regen := true
	var lock_point = null              # world-space Vector3 to pull steering toward, or null

var tuning: Tuning
var power: Power.Mode = Power.Mode.BALANCED
var drift := false
var boosting := false
var velocity := Vector3.ZERO
var angular := Vector3.ZERO
var throttle := 0.0
var bank := 0.0
var energy := 1.0
var shield := 1.0
var dodge := 0.0
var dodge_dir := Vector3.ZERO

func _init(flight_tuning: Tuning = null) -> void:
	tuning = flight_tuning if flight_tuning else Tuning.new()

func reset() -> void:
	power = Power.Mode.BALANCED
	drift = false
	boosting = false
	velocity = Vector3.ZERO
	angular = Vector3.ZERO
	throttle = 0.0
	bank = 0.0
	energy = 1.0
	shield = 1.0
	dodge = 0.0
	dodge_dir = Vector3.ZERO

func launch() -> void:
	velocity = Vector3.FORWARD * tuning.launch_speed

func cycle_power() -> void:
	power = Power.next(power)

# Returns false when there is no energy or an evade is already running.
func try_evade(strafe: float, lift: float, basis: Basis) -> bool:
	if energy <= tuning.evade_cost or dodge > 0.0:
		return false
	if absf(strafe) + absf(lift) < 0.15: strafe = 1.0
	dodge_dir = basis * Vector3(strafe, lift, 0).normalized()
	dodge = tuning.evade_duration
	energy -= tuning.evade_cost
	return true

func step(pilot: Node3D, cmd: Command, dt: float) -> void:
	var t := tuning
	dodge = maxf(0.0, dodge - dt)
	var steer := cmd.steer
	var axes := pilot.basis
	if cmd.lock_point != null:
		var look: Vector3 = axes.inverse() * pilot.position.direction_to(cmd.lock_point)
		var yaw := atan2(look.x, -look.z)
		steer = (steer + Vector2(yaw, -asin(clampf(look.y, -1.0, 1.0))) * t.lock_pull).limit_length()
	angular = angular.lerp(Vector3(-steer.y, -steer.x, cmd.roll), 1.0 - exp(-dt * t.turn_smoothing))
	axes = (axes * Basis.from_euler(angular * t.turn_rate * dt)).orthonormalized()
	pilot.basis = axes
	var input := cmd.move
	var engines: float = t.engine_scale[power]
	var boost_now := cmd.boost and energy > (0.0 if boosting else t.boost_min_energy)
	if boost_now and not boosting: boost_started.emit()
	boosting = boost_now
	if boosting:
		energy = maxf(0.0, energy - dt * t.boost_drain[power])
		input.z = -1.0
	else:
		energy = minf(1.0, energy + dt * t.energy_regen[power])
	if cmd.shield_regen:
		shield = minf(1.0, shield + dt * t.shield_regen[power])
	var cruise: float = t.cruise_speed if cmd.cruise else 0.0
	var desired := input * t.max_speed * engines
	if is_zero_approx(input.z):
		desired.z = -cruise
		if cmd.launch_time < t.launch_ramp_time:
			desired.z = lerpf(-t.launch_speed, -cruise, cmd.launch_time / t.launch_ramp_time)
	if boosting:
		desired.z = -t.boost_speed * engines
	if drift:
		velocity = (velocity + axes * input * dt * engines * (t.drift_boost_accel if boosting else t.drift_accel)).limit_length(t.drift_max_speed * engines)
	else:
		velocity = velocity.move_toward(axes * desired, dt * engines * (t.boost_accel if boosting else t.accel))
	var movement := velocity
	if dodge > 0.0:
		movement += dodge_dir * t.evade_impulse * sin(PI * dodge / t.evade_duration)
	pilot.position += movement * dt
	bank = lerpf(bank, steer.x * -t.bank_from_steer - input.x * t.bank_from_strafe, 1.0 - exp(-dt * t.bank_smoothing))
	throttle = lerpf(throttle, clampf(t.throttle_base + velocity.length() / t.throttle_speed_scale, t.throttle_base, 1.0), 1.0 - exp(-dt * t.throttle_smoothing))
