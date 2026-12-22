extends SceneTree
# Combat characterization. Run: scripts/godot --headless --script res://tests/combat/combat_test.gd
# Step just the enemy simulation to keep the pilot and launched bolts at known coordinates.
# Observe the HUD, rendered telegraphs, projectiles and end screen, never AI state or timers.
const Boss = preload("res://gameplay/boss.gd")
const DT := 1.0 / 60.0
var game
var failures := 0
var started := false

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: failures += 1

func _initialize() -> void:
	game = load("res://main.tscn").instantiate()
	game.set_physics_process(false)
	root.add_child(game)

func _process(_delta: float) -> bool:
	if started:
		print("FAIL test aborted by a script error")
		quit(1)
		return false
	started = true
	game.controls.persist = false
	game.autopause = false
	targets()
	for role in 3:
		fighter(role)
	evasion()
	stage_validation()
	boss()
	# Run the same mission assertions with an extra plate of a different size.
	var original := Boss.stages
	Boss.stages = original.duplicate()
	Boss.stages.append(Boss.Stage.new(330, 6.0, [Boss.Fan.new(1.1)]))
	boss()
	Boss.stages = original
	game.free()
	quit(1 if failures > 0 else 0)
	return false

func spawn(wave: int) -> void:
	game.launch()
	game.flight.velocity = Vector3.ZERO
	game.change_phase(game.ScoreCatalog.Phase.COMBAT)
	game.spawn_wave(wave)

func targets() -> void:
	spawn(1)
	var far = game.enemies[0]
	var near = game.enemies[1]
	var rear = game.enemies[2]
	far.node.position = Vector3(0, 0, -500)
	near.node.position = Vector3(10, 0, -100)
	rear.node.position = Vector3(0, 0, 20)
	check(game.nearest_target() == near, "range outweighs a small angle advantage")
	near.node.position.x = 40
	check(game.nearest_target() == far, "alignment outweighs a large range advantage")
	game.action_pressed(game.Controls.TARGET)
	game.hit(far, 50.0, far.node.position)
	game.step(DT)
	check(not game.hud_data().locked and game.hud_data().targets[0].selected, "survivor replaces the dead locked target")
	game.hit(near, 50.0, near.node.position)
	check(not game.nearest_target() and game.nearest_target(true) == rear, "only all-angle search sees a rear target")
	game.action_pressed(game.Controls.TARGET)
	check(game.hud_data().targets[0].selected and game.hud_data().locked, "lock selects the rear target")

	spawn(1)
	var foe = game.enemies[1]
	game.target = foe
	# A 3:4:5 triangle scaled by 108. The crossing takes exactly one second at 540.
	foe.node.position = Vector3(0, 0, -432)
	foe.vel = Vector3(324, 0, 0)
	var crossing := Vector3(324, 0, -432)
	check(game.intercept(foe).is_equal_approx(crossing), "known crossing intercept")
	check(game.hud_data().lead.distance_to(game.camera.unproject_position(crossing)) < 0.1, "HUD projects the crossing intercept")
	game.aim = crossing.normalized().rotated(Vector3.UP, 0.084)
	check_shot(crossing, "inside the snap cone the shot meets the projected intercept")
	game.aim = crossing.normalized().rotated(Vector3.UP, 0.086)
	check_shot(game.aim * 180.0, "outside the snap cone the manual shot is unchanged")
	foe.vel = Vector3(0, 0, -108)
	check(game.intercept(foe).is_equal_approx(Vector3(0, 0, -540)), "retreating target intercept")
	foe.node.position.z = -1500
	check(game.intercept(foe).is_equal_approx(Vector3(0, 0, -1716)), "distant lead caps at two seconds")

func check_shot(point: Vector3, label: String) -> void:
	game.shoot()
	var bolt = game.bolts.back()
	check(bolt.v.normalized().is_equal_approx(bolt.node.position.direction_to(point)), label)

func isolate(role: int) -> Node3D:
	spawn(2)
	var ship: Node3D = game.enemies[role].node
	for foe in game.enemies.duplicate():
		if foe.node != ship:
			game.hit(foe, 50.0, foe.node.position)
	return ship

func telegraph() -> MeshInstance3D:
	for child in game.get_children():
		if child is MeshInstance3D and child.visible and child.mesh == game.line_mesh and not child.is_queued_for_deletion():
			return child
	return null

func ticks(count: int) -> void:
	for i in count:
		game.update_enemies(DT)

func fighter(role: int) -> void:
	var ship := isolate(role)
	var label := "fighter %d " % role
	game.flight.velocity = Vector3(18, 0, 0)
	for i in 300:
		ticks(1)
		if game.hud_data().warning == "Hostile aiming": break
	var line := telegraph()
	check(line != null and game.hud_data().warning == "Hostile aiming", label + "tracks with a warning")
	if not line: return
	var point := Vector3.ZERO
	var elapsed := 0.0
	for i in 60:
		elapsed += DT
		point = Vector3.RIGHT * 13.5 * minf(1.3, ship.position.length() / 112.0)
		ticks(1)
		if game.hud_data().warning == "Shot line locked. Break!": break
	check(absf(elapsed - 0.46) < 2 * DT, label + "locks in the final 0.34s of the 0.8s charge")
	check(line.visible and line.scale.x > 0.4 and line.material_override.albedo_color.g < 0.3, label + "line turns red on lock")
	game.pilot.position.x = 42
	game.flight.velocity = Vector3(-80, 0, 0)
	ticks(10)
	check((-line.basis.z).normalized().angle_to(ship.position.direction_to(point)) < 0.0001, label + "course change leaves aim frozen")
	ticks(30)
	check(not line.visible and game.hud_data().warning.is_empty(), label + "line and warning clear")
	check(game.bolts.size() == [2, 3, 1][role], label + "keeps its double, fan or single pattern")
	for i in game.bolts.size():
		var bolt = game.bolts[i]
		var dir: Vector3 = bolt.node.position.direction_to(point)
		if role == 1:
			dir = (dir + dir.cross(Vector3.UP).normalized() * (i - 1) * 0.055).normalized()
		check(bolt.hostile and bolt.v.distance_to(dir * 112.0) < 0.01, label + "bolt %d follows the frozen pattern" % i)

func track(aim_ticks: int) -> Vector3:
	var ship := isolate(0)
	game.rng.seed = 1
	for i in 145:
		game.aim = ship.position.normalized() if i < aim_ticks else Vector3.BACK
		ticks(1)
	return ship.position

func evasion() -> void:
	var clear := track(0)
	var once := track(92)
	check(clear.distance_to(once) > 5.0, "settled aim provokes a sideways break")
	check(once.is_equal_approx(track(145)), "continued aim cannot trigger another break during cooldown")

const LANCE := "Lance charging. Break aside!"
const CURTAIN := "Spore curtain. Slip through the gap!"
const FAN := "Shard fan. Strafe clear!"

func stage_validation() -> void:
	var output := []
	var exit_code := OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--quit-after", "3", "--script", "res://tests/combat/invalid_stage.gd",
	], output, true)
	var log := "".join(output)
	check(exit_code == 1 and log.contains("Incomplete boss stage or attack definition")
		and not log.contains("SCRIPT ERROR"), "invalid stages stop game startup with exit code 1")
	var valid := Boss.Stage.new(700, 7.5, [Boss.Lance.new(1.35)])
	check(Boss.valid_stages([valid]), "a complete stage is accepted")
	var no_lanes := Boss.Curtain.new(1.6, 85, Boss.Curtain.LANES)
	check(not Boss.valid_stages([valid, Boss.Stage.new(700, 7.5, [no_lanes])]),
		"a curtain with no firing lanes is rejected")
	var no_tracking := Boss.Lance.new(Boss.LOCK_TIME)
	check(not Boss.valid_stages([Boss.Stage.new(700, 7.5, [no_tracking])]),
		"a charge no longer than the lock window is rejected")

func boss() -> void:
	spawn(3)
	var first: Node3D = game.enemies[0].node
	spawn(3)
	check(first.is_queued_for_deletion() and not telegraph(), "reset before the first attack removes the boss")
	var heart = game.enemies[0]
	game.aim = heart.node.position.normalized().rotated(Vector3.UP, 0.099)
	check_shot(heart.node.position, "boss snap uses its wider cone")
	game.aim = heart.node.position.normalized().rotated(Vector3.UP, 0.101)
	check_shot(game.aim * 180.0, "manual aim beyond the boss cone")
	# Subtract each completed plate from full health independently of the game's floor calculation.
	var total := 0.0
	for stage in Boss.stages:
		total += stage.hp
	var floor_hp := total
	var count := Boss.stages.size()
	for plate in count:
		floor_hp -= Boss.stages[plate].hp
		if plate < 3:
			check(Boss.stages[plate].hp == 700, "original plate %d has 700 HP" % (plate + 1))
		game.hit(heart, 100000.0, heart.node.position)
		check(is_equal_approx(game.hud_data().boss_hp * total, floor_hp + 1.0), "sealed plate %d stops damage above its floor" % (plate + 1))
		# Include entry/recovery after spawning or staggering.
		wait_attack(5.5 if plate == 0 else 4.4)
		if plate == 0:
			attack(LANCE, 1.35, 150, 1.1)
			attack(CURTAIN, 1.6, 85, 1.4, 3)
			check(game.hud_data().boss_exposed, "first cycle exposes the core")
			ticks(449)
			check(game.hud_data().boss_exposed, "first exposure lasts 7.5 seconds")
			ticks(3)
			check(not game.hud_data().boss_exposed and game.hud_data().objective.contains("1/%d sealed" % count), "expired exposure reseals the same plate")
			wait_attack(1.4 - 2 * DT)
			attack(LANCE, 1.35, 150, 1.1)
			attack(CURTAIN, 1.6, 85, 1.4, 3)
		elif plate == 1:
			attack(LANCE, 1.2, 150, 1.1)
			attack(FAN, 1.1, 125, 1.0)
			attack(CURTAIN, 1.5, 92, 1.4, 2)
		elif plate == 2:
			attack(CURTAIN, 1.4, 100, 1.4, 2)
			attack(LANCE, 1.05, 150, 1.1)
			attack(FAN, 1.0, 125, 1.0)
			attack(LANCE, 1.05, 150, 1.1)
		else:
			# Additional plates must still open, take damage and reach the correct floor.
			for i in 3600:
				if game.hud_data().boss_exposed: break
				ticks(1)
		var hud: Dictionary = game.hud_data()
		check(hud.boss_exposed and hud.objective.contains("%d/%d" % [plate + 1, count]), "cycle opens plate %d" % (plate + 1))
		game.hit(heart, 1.0 if plate == 0 else 5000.0, heart.node.position)
		hud = game.hud_data()
		check(not hud.boss_exposed and is_equal_approx(hud.boss_hp * total, floor_hp) and hud.mode == "boss", "exact or excess damage stops at plate floor %d" % floor_hp)
	game.action_pressed(game.Controls.TARGET)
	check(not game.nearest_target(true) and not game.hud_data().targets[0].selected and not game.hud_data().locked,
		"collapsing boss cannot be targeted or locked")
	ticks(275)
	game.damage(100.0)
	check(game.mode == "boss" and game.hud_data().hull == 1.0, "pilot is immune during collapse")
	ticks(3)
	check(game.mode == "victory" and game.enemies.is_empty() and last_line.is_queued_for_deletion(), "only completed collapse wins and frees the line")

var last_line: MeshInstance3D

func wait_attack(seconds: float) -> void:
	for i in 400:
		var hud: Dictionary = game.hud_data()
		if hud.boss_exposed or not hud.warning.is_empty():
			check(absf(i * DT - seconds) < 3 * DT, "recovery lasts %.2fs" % seconds)
			return
		ticks(1)
	check(false, "next telegraph or exposure begins")

func attack(warning: String, charge: float, speed: float, recovery: float, gap := 0) -> void:
	check(game.hud_data().warning == warning and telegraph() != null, warning)
	var before: int = game.bolts.size()
	# Before lock a changed course moves the line, even for the slowest curtain.
	game.flight.velocity = Vector3.RIGHT * 40
	ticks(1)
	var tracking := telegraph()
	var origin_now: Vector3 = game.enemies[0].node.position
	var lead := Vector3.RIGHT * 30.0 * minf(1.3, origin_now.length() / speed)
	check(tracking != null and (-tracking.basis.z).angle_to(origin_now.direction_to(lead)) < 0.0001,
		"charging line leads a moving pilot")
	game.flight.velocity = Vector3.ZERO
	var elapsed := 1
	while game.hud_data().warning == warning and elapsed < 120:
		ticks(1)
		elapsed += 1
	last_line = telegraph()
	check(absf(elapsed * DT - (charge - 0.4)) < 2 * DT, "lock starts 0.4s before firing")
	check(game.hud_data().warning == "FIRING. Move now!" and last_line != null and last_line.material_override.albedo_color.g < 0.3, "red line and warning signal lock")
	# A late change of velocity must not steer the pattern off the frozen origin.
	game.flight.velocity = Vector3.RIGHT * 75
	while game.bolts.size() == before and elapsed < 150:
		ticks(1)
		elapsed += 1
	game.flight.velocity = Vector3.ZERO
	check(absf(elapsed * DT - charge) < 2 * DT and not telegraph() and game.hud_data().warning == "", "fires after %.2fs and hides warning and line" % charge)
	if warning == LANCE:
		for shot in 3:
			check(game.bolts.size() == before + shot + 1, "lance bolt %d" % (shot + 1))
			if shot < 2:
				ticks(14)
				check(game.bolts.size() == before + shot + 1, "lance waits 0.24s")
				ticks(1)
		recovery -= 30 * DT
	var shots: Array = game.bolts.slice(before)
	var lane_count := Boss.Curtain.LANES
	check(shots.size() == (lane_count - gap if gap else (5 if warning == FAN else 3)), "pattern count")
	var lanes := []
	var correct := true
	for i in shots.size():
		var bolt = shots[i]
		var origin: Vector3 = bolt.node.position
		var dir := origin.direction_to(Vector3.ZERO)
		var expected := dir
		var scale := 1.0
		var damage := 0.12
		match warning:
			LANCE:
				scale = 1.7
				damage = 0.24
			FAN:
				expected = (dir + dir.cross(Vector3.UP).normalized() * (i - 2) * 0.05).normalized()
			CURTAIN:
				scale = 1.15
				damage = 0.13
				var right := Vector3.RIGHT.slide(dir).normalized()
				var left_edge := -7.0 * (lane_count - 1)
				var offset: float = bolt.v.dot(right) / bolt.v.dot(dir) * origin.length()
				var lane := roundi((offset - left_edge) / 14.0)
				lanes.append(lane)
				expected = origin.direction_to(right * (left_edge + lane * 14.0))
		correct = correct and bolt.hostile and bolt.v.distance_to(expected * speed) < 0.01 \
			and is_equal_approx(bolt.damage, damage) and is_equal_approx(bolt.node.scale.x, 0.55 * scale)
	check(correct, "bolt paths, speed, damage and scale")
	if gap:
		var valid_gap := false
		for start in range(lane_count - gap + 1):
			if lanes == range(start) + range(start + gap, lane_count):
				valid_gap = true
		check(valid_gap, "curtain has one contiguous %d-lane gap" % gap)
	wait_attack(recovery)
