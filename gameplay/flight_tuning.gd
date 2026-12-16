class_name FlightTuning
extends Resource
# Every number that shapes how the fighter handles. Script defaults equal v0.1 handling;
# gameplay/handling/flight_v01.tres spells them out explicitly. Per-power arrays are
# indexed by Power.Mode: BALANCED, ENGINES, SHIELDS, WEAPONS.

@export_group("Thrust")
## Full-input speed on strafe (x), lift (y) and fore/aft (z), before the engine scale.
@export var max_speed := Vector3(64.0, 64.0, 99.0)
@export var cruise_speed := 18.0
## Speed the launch eases from to cruise over launch_ramp_time seconds; also the starting velocity.
@export var launch_speed := 52.0
@export var launch_ramp_time := 2.0
@export var accel := 128.0
@export var boost_accel := 200.0
@export var boost_speed := 186.0

@export_group("Drift")
@export var drift_accel := 81.0
@export var drift_boost_accel := 154.0
@export var drift_max_speed := 222.0

@export_group("Turning")
## Pitch, yaw and roll rates in rad/s at full deflection.
@export var turn_rate := Vector3(1.45, 1.68, 2.25)
## Exponential smoothing of angular velocity toward the commanded rate.
@export var turn_smoothing := 14.0
## How strongly a target lock pulls steering toward the intercept point.
@export var lock_pull := 1.9

@export_group("Bank and throttle")
@export var bank_from_steer := 0.34
@export var bank_from_strafe := 0.2
@export var bank_smoothing := 6.0
@export var throttle_base := 0.14
@export var throttle_speed_scale := 132.0
@export var throttle_smoothing := 5.0

@export_group("Boost")
## Energy needed to start a boost; once boosting it runs until empty.
@export var boost_min_energy := 0.14

@export_group("Evade")
@export var evade_cost := 0.24
@export var evade_impulse := 165.0
@export var evade_duration := 0.42

@export_group("Power modes")
@export var engine_scale: Array[float] = [1.0, 1.36, 0.9, 0.9]
@export var boost_drain: Array[float] = [0.28, 0.16, 0.28, 0.28]
@export var energy_regen: Array[float] = [0.16, 0.24, 0.16, 0.16]
@export var shield_regen: Array[float] = [0.065, 0.065, 0.18, 0.065]
## Multiplies the weapon fire interval.
@export var fire_interval_scale: Array[float] = [1.0, 1.0, 1.0, 0.72]
## Multiplies incoming damage before shields.
@export var damage_taken_scale: Array[float] = [1.0, 1.0, 0.72, 1.0]
