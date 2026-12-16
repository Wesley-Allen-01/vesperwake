extends SceneTree
# Headless, scene-free test of the flight module.
# Run: scripts/godot --headless --script res://tests/flight/flight_test.gd

const Flight = preload("res://gameplay/flight.gd")
const Power = preload("res://gameplay/power.gd")
const Tuning = preload("res://gameplay/flight_tuning.gd")
const DT := 1.0 / 60.0

var failures := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: failures += 1

func tuning(name: String) -> Tuning:
	return load("res://gameplay/handling/flight_%s.tres" % name)

# Full thrust (boost speed), no input, assist on: measure time and distance to settle at cruise.
func settle(t: Tuning) -> Dictionary:
	var f := Flight.new(t)
	var pilot := Node3D.new()
	f.velocity = Vector3.FORWARD * t.boost_speed
	var cmd := Flight.Command.new()
	cmd.cruise = true
	var time := 0.0
	while absf(f.velocity.length() - t.cruise_speed) > 0.01 and time < 30.0:
		f.step(pilot, cmd, DT)
		time += DT
	var out := {"time": time, "distance": -pilot.position.z, "speed": f.velocity.length()}
	pilot.free()
	return out

func _init() -> void:
	var v01 := tuning("v01")
	check(v01 != null, "flight_v01.tres loads as FlightTuning")
	var defaults := Tuning.new()
	for prop in Tuning.new().get_property_list():
		if prop.usage & PROPERTY_USAGE_STORAGE and prop.name != "script" and prop.name != "resource_name":
			check(v01.get(prop.name) == defaults.get(prop.name), "v01 %s == script default" % prop.name)

	var r := settle(v01)
	# Analytic: (186-18)/128 = 1.3125 s over (186^2-18^2)/(2*128) = 133.8 m.
	print("v01 settle: %.3f s, %.2f m, speed %.2f" % [r.time, r.distance, r.speed])
	check(absf(r.time - 1.3125) < 0.03, "v01 settles to cruise in ~1.31 s")
	check(absf(r.distance - 133.8) < 2.0, "v01 settles within ~134 m")
	check(absf(r.speed - 18.0) < 0.05, "v01 settles at cruise speed 18")

	var c := settle(tuning("compare"))
	print("compare settle: %.3f s, %.2f m" % [c.time, c.distance])
	check(c.time > r.time * 2.0 and c.distance != r.distance, "compare preset changes settle time and distance")

	var f := Flight.new(v01)
	check(f.power == Power.Mode.BALANCED, "starts in BALANCED")
	f.cycle_power()
	check(f.power == Power.Mode.ENGINES and Power.label(f.power) == "ENG", "cycle -> ENGINES / ENG")
	f.cycle_power(); f.cycle_power(); f.cycle_power()
	check(f.power == Power.Mode.BALANCED, "power cycle wraps to BALANCED")
	check(f.try_evade(1.0, 0.0, Basis.IDENTITY) and f.dodge == v01.evade_duration and not f.try_evade(1.0, 0.0, Basis.IDENTITY), "evade spends energy once")
	f.reset()
	check(f.energy == 1.0 and f.dodge == 0.0 and not f.drift, "reset restores flight state")
	quit(1 if failures > 0 else 0)
