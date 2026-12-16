extends RefCounted

# A deterministic pilot. It plays the live game through its inputs and menus:
# the survey, three waves, the armored boss, defeat by standing still, retry and replay.
# Pass -- --smoke-test [--capture-dir=/absolute/path] or -- --benchmark.
const Power = preload("res://gameplay/power.gd")
const DT = 1.0 / 60.0
const HELD = ["ahead","back","left","right","up","down","aim_l","aim_r","aim_u","aim_d","fire","boost","roll_l","roll_r"]
# Real seconds a capture waits so fading panels (title, settings, HUD) are fully in.
const SETTLE = {"menu":4.0, "settings":3.0, "controls":2.0, "launch":3.0, "victory":3.0, "defeat":3.0}
const STAGE_TICKS = {"idle":24000, "fight":14000, "boss":22000}
var game
var capture_dir := ""
var benchmark := false
var stage := "menu"
var style := "idle"
var wait := 0
var wait_until := 0
var pending := ""
var previous := 0
var samples := []
var sampling := ""
var warmup := 0
var peak_enemies := 0
var peak_bolts := 0
var completed := []
var failures := 0
var ticks := 0
var stage_ticks := 0
var frames := 0
var flags := {}
var marks := {}
var boss_start_hp := 0.0
# Balance probes: --pilot=novice reacts late and never rolls; --pilot=lazy only locks and holds fire.
var profile := "expert"

func start(root) -> void:
	game = root
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
		if arg == "--benchmark":
			benchmark = true
		if arg == "--no-vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if arg.begins_with("--pilot="):
			profile = arg.trim_prefix("--pilot=")
	if DisplayServer.get_name() == "headless" and (not capture_dir.is_empty() or benchmark):
		check(false, "render diagnostics need a display")
		game.quit_game(1)
		return
	if not capture_dir.is_empty():
		check(DirAccess.make_dir_recursive_absolute(capture_dir) == OK, "capture directory")
	print("SMOKE start  renderer=", RenderingServer.get_current_rendering_method(),
		" driver=", RenderingServer.get_current_rendering_driver_name(), " adapter=", RenderingServer.get_video_adapter_name(),
		" window=", DisplayServer.window_get_size(), " viewport=", game.get_viewport().get_visible_rect().size,
		" scale=", game.get_viewport().scaling_3d_scale, " vsync=", DisplayServer.window_get_vsync_mode(),
		" settings=", game.controls.settings)
	hold("menu")

func check(ok: bool, item: String) -> void:
	if not ok:
		failures += 1
		push_error("SMOKE failed " + item)
	else:
		print("SMOKE ok  ", item)

func hold(label: String) -> void:
	print("SMOKE state  ", label, "  t=", snappedf(game.mission_time,0.01), "  hull=", snappedf(game.hull,0.01),
		"  shield=", snappedf(game.flight.shield,0.01), "  kills=", game.kills)
	if capture_dir.is_empty(): return
	pending = label
	wait = 5
	wait_until = Time.get_ticks_msec() + int(SETTLE.get(label, 0.5) * 1000.0)

func go(next: String, next_style: String) -> void:
	print("SMOKE stage  ", stage, " -> ", next, "  t=", snappedf(game.mission_time,0.01), "  ticks=", stage_ticks)
	stage = next
	style = next_style
	stage_ticks = 0

func sample(label: String) -> void:
	if not benchmark or label in completed: return
	sampling = label
	warmup = 24
	samples.clear()
	peak_enemies = 0
	peak_bolts = 0
	previous = Time.get_ticks_usec()
	print("BENCHMARK starting ",label)

func record() -> void:
	var now := Time.get_ticks_usec()
	var interval := float(now - previous) / 1000.0
	previous = now
	if warmup > 0:
		warmup -= 1
		return
	samples.append(interval)
	peak_enemies = maxi(peak_enemies, game.enemies.size())
	peak_bolts = maxi(peak_bolts, game.bolts.size())
	if samples.size() < 180: return
	samples.sort()
	var mean := 0.0
	for value in samples: mean += value / samples.size()
	var video := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	print("BENCHMARK ", sampling, " frames=",samples.size(), " mean_ms=",snappedf(mean,0.01),
		" median_ms=",snappedf(samples[90],0.01), " p95_ms=",snappedf(samples[170],0.01),
		" p99_ms=",snappedf(samples[178],0.01), " worst_ms=",snappedf(samples[-1],0.01),
		" video_MiB=",snappedf(video/1048576.0,0.1),
		" draws=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" triangles=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		" peak_bolts=",peak_bolts, " peak_enemies=",peak_enemies, " vsync=", DisplayServer.window_get_vsync_mode())
	completed.append(sampling)
	sampling = ""

func tick(_dt: float) -> void:
	frames += 1
	if stage == "done": return
	if wait > 0:
		if wait > 1:
			wait -= 1
		elif Time.get_ticks_msec() >= wait_until:
			wait = 0
			var image: Image = game.get_viewport().get_texture().get_image()
			var file := capture_dir.path_join(pending + ".png")
			check(image.save_png(file) == OK, "capture " + file + " " + str(image.get_size()))
		return
	if sampling != "":
		record()
		advance()
		return
	for substep in (40 if capture_dir.is_empty() else 6):
		ticks += 1
		stage_ticks += 1
		if failures > 0 or ticks > 90000 or stage_ticks > STAGE_TICKS.get(stage, 6000):
			check(false, "pilot stalled at " + stage + ", mode " + game.mode + ", phase_time " + str(snappedf(game.phase_time, 0.1)))
			done()
			return
		run_stage()
		if stage == "done": return
		if wait > 0 or sampling != "": return
		advance()

func advance() -> void:
	drive()
	game.step(DT)

func run_stage() -> void:
	if profile != "expert" and (game.mode == "victory" or game.mode == "defeat"):
		print("SMOKE balance  pilot=", profile, "  outcome=", game.mode, "  stage=", stage, "  t=", snappedf(game.mission_time, 1.0),
			"  hull=", snappedf(game.hull, 0.01), "  kills=", game.kills, "  boss=", game.enemies.map(func(e): return snappedf(e.hp, 1.0)),
			"  hits=", game.stats.hits, "  fired=", game.stats.fired, "  exposures=", game.stats.exposures)
		done()
		return
	match stage:
		"menu":
			check(game.mode == "menu", "title")
			game.choose(1)
			hold("settings")
			stage = "settings"
		"settings":
			game.choose(0)
			check(game.mapping and game.menu_items().size() == 8, "input bindings panel")
			hold("controls")
			stage = "controls"
		"controls":
			game.back()
			game.back()
			game.choose(0)
			check(game.mode == "flight", "launch")
			check(game.leg == 0 and game.beacon.visible, "first beacon placed")
			hold("launch")
			go("launch", "nav")
		"launch":
			if game.mission_time >= 1.3:
				check(game.pilot.position.z < -60.0, "flight responds to thrust")
				game.action_pressed("drift")
				game.action_pressed("power")
				game.action_pressed("dodge")
				check(game.flight.drift and game.flight.power == Power.Mode.ENGINES and game.flight.dodge > 0.0, "drift, power, evade")
				game.action_pressed("drift")
				game.back()
				check(game.mode == "paused", "pause")
				game.choose(0)
				go("leg1", "nav")
		"leg1":
			if game.mission_time >= 4.5 and not flags.has("chase"):
				flags.chase = true
				hold("chase")
			if game.mission_time >= 5.0 and not flags.has("quiet"):
				flags.quiet = true
				sample("quiet")
			if game.mission_time >= 7.0 and not flags.has("cockpit"):
				flags.cockpit = true
				game.action_pressed("view")
				check(game.cockpit and game.cockpit_view.visible and not game.exterior.visible, "cockpit")
				hold("cockpit")
			if game.leg >= 1:
				check(game.mission_time > 10.0, "survey takes flying time")
				if game.cockpit:
					game.action_pressed("view")
				hold("beacon")
				go("astray", "away")
		"astray":
			if game.guide:
				check(game.message.contains("Off course") and game.hud_data().objective.contains("Kestrels"), "off-course guidance")
				game.hud._msg_age = 9.0
				game.announce(game.message, 3.2)
				check(game.hud._msg_age < 0.5, "a repeated message is shown again")
				go("leg2", "nav")
		"leg2":
			if game.leg >= 3:
				check(game.gate_timer > 0.0 and game.stats.auto_scans == 0, "gate opens after a flown survey")
				marks.gate = game.mission_time
				hold("gate")
				go("gate", "hover")
		"gate":
			if game.mode == "combat":
				check(game.enemies.size() == 3 and game.wave == 1, "first wave emerges")
				game.action_pressed("target")
				check(game.locked, "target lock")
				game.action_pressed("target")
				check(not game.locked, "lock release")
				go("fight", "fight")
		"fight":
			if game.phase_time >= 3.0 and not flags.has("combat"):
				flags.combat = true
				hold("combat")
			if ((game.bolts.size() >= 4 and game.enemies.size() >= 2) or game.phase_time >= 14.0) and not flags.has("dense"):
				flags.dense = true
				sample("dense")
			if game.mode == "boss":
				check(game.evolved and game.kills == game.MISSION_SIZE, "eliminations and evolution")
				check(game.hull > 0.3, "hull survived the swarm")
				marks.boss = game.mission_time
				boss_start_hp = game.enemies[0].hp
				hold("boss")
				go("boss", "boss")
		"boss":
			var boss = game.enemies[0] if not game.enemies.is_empty() else {}
			if not boss.is_empty():
				if boss.mode == "tele" and not flags.has("tele"):
					flags.tele = true
					sample("boss")
				if boss.mode != "enter" and not flags.has("armor"):
					flags.armor = true
					check(boss.hp >= boss_start_hp - 120.0 and not boss.exposed and game.stats.deflected > 0, "armor deflects fire hp=%s start=%s deflected=%s" % [boss.hp, boss_start_hp, game.stats.deflected])
				if boss.mode != "enter" and not flags.has("boss_close") and not game.cockpit \
						and boss.node.position.distance_to(game.pilot.position) < 135.0:
					flags.boss_close = true
					hold("boss-close")
				if boss.exposed and not flags.has("exposed"):
					flags.exposed = true
					hold("exposed")
				elif flags.has("exposed") and not flags.has("boss_cockpit") and not game.cockpit and boss.exposed:
					flags.boss_cockpit = true
					game.action_pressed("view")
					hold("boss-cockpit")
				if not boss.exposed and flags.has("exposed") and game.cockpit:
					game.action_pressed("view")
			if game.mode == "victory":
				var stats: Dictionary = game.stats
				check(game.hull > 0.0 and game.enemies.is_empty(), "victory")
				check(stats.exposures >= 3 and stats.ruptures == 2, "three exposed plates")
				check(stats.telegraphs >= 8, "telegraphed attacks")
				var total: float = game.mission_time
				check(total >= 100.0 and total <= 420.0, "mission lasts minutes: " + str(snappedf(total, 1.0)) + "s")
				print("SMOKE timing  survey=", snappedf(marks.gate, 1.0), "s  swarm=", snappedf(marks.boss - marks.gate, 1.0),
					"s  boss=", snappedf(total - marks.boss, 1.0), "s  total=", snappedf(total, 1.0), "s  dodged_by_evade=", stats.dodged)
				hold("victory")
				go("replay", "idle")
			elif game.mode == "defeat":
				check(false, "autopilot lost the boss fight")
		"replay":
			game.hud._drift_t = 99.0
			game.hud._evo_t = 99.0
			game.hud._cam_t = 99.0
			game.choose(0)
			check(game.mode == "flight" and not game.evolved and game.kills == 0 and game.leg == 0 and game.stats.telegraphs == 0, "replay reset")
			check(game.hud._msg == "Kestrel flight, clear to launch." and game.hud._msg_age < 0.5, "launch line shows again after a replay")
			check(game.hud._drift_t >= 99.0 and game.hud._evo_t >= 99.0 and game.hud._cam_t >= 99.0, "restart plays no toggle pulse")
			go("idle", "idle")
		"idle":
			if stage_ticks % 600 == 0:
				print("SMOKE idle t=", snappedf(game.mission_time,1.0), " phase=", game.phase, " hull=", snappedf(game.hull,0.01), " shield=", snappedf(game.flight.shield,0.01), " enemies=", game.enemies.size(), " leg=", game.leg, " autos=", game.stats.auto_scans, " fired=", game.stats.fired, " hits=", game.stats.hits, " vel=", game.flight.velocity.length(), " hp=", game.enemies.map(func(e): return snappedf(e.hp,0.1)))
			if game.mode == "defeat":
				check(game.hull == 0.0 and game.kills == 0, "defeat for a pilot who never acts")
				check(game.stats.auto_scans >= 1 and game.stats.guided >= 1, "stalled pilot is guided then carried to the gate")
				hold("defeat")
				go("retry", "idle")
		"retry":
			game.choose(0)
			check(game.mode == "flight" and game.hull == 1.0 and game.enemies.is_empty() and game.leg == 0 and not game.guide, "retry")
			game.back()
			game.choose(3)
			check(game.mode == "menu", "return to title")
			done()

# -- pilot --------------------------------------------------------------

func press(action: String, strength := 1.0) -> void:
	if strength > 0.01:
		Input.action_press(action, minf(1.0, strength))

func release() -> void:
	for action in HELD:
		Input.action_release(action)

func steer_at(point: Vector3, gain := 2.6) -> float:
	var look: Vector3 = game.pilot.basis.inverse() * (point - game.pilot.position)
	if look.length_squared() < 0.0001: return 0.0
	look = look.normalized()
	var steer := (Vector2(atan2(look.x, -look.z), -asin(clampf(look.y, -1.0, 1.0))) * gain).limit_length(1.0)
	press("aim_r", steer.x)
	press("aim_l", -steer.x)
	press("aim_d", steer.y)
	press("aim_u", -steer.y)
	return look.angle_to(Vector3.FORWARD)

func strafe(world_dir: Vector3, amount := 1.0) -> void:
	var local: Vector3 = game.pilot.basis.inverse() * world_dir
	press("right" if local.x > 0.0 else "left", absf(local.x) * amount)
	press("up" if local.y > 0.0 else "down", absf(local.y) * amount)

func drive() -> void:
	release()
	if not game.flying():
		return
	match style:
		"nav": fly_to(game.BEACONS[mini(game.leg, 2)].pos)
		"away":
			var spot: Vector3 = game.BEACONS[game.leg].pos
			var out: Vector3 = (game.pilot.position - spot).normalized()
			steer_at(game.pilot.position + out * 600.0)
			press("ahead")
		"fight": fight()
		"boss": fight_boss()

func fly_to(spot: Vector3) -> void:
	var dist: float = game.pilot.position.distance_to(spot)
	var error := steer_at(spot)
	if error < 0.6 and dist > 150.0:
		press("ahead")
		if dist > 500.0 and game.flight.energy > 0.6 and error < 0.2:
			press("boost")

func want_power(wanted: Power.Mode) -> void:
	if game.flight.power != wanted:
		game.action_pressed("power")

func fight() -> void:
	if profile == "lazy":
		if not game.locked:
			game.action_pressed("target")
		press("fire")
		return
	want_power(Power.Mode.WEAPONS)
	var foe: Dictionary = game.target if not game.target.is_empty() else game.nearest_target(true)
	if foe.is_empty():
		return
	var error := steer_at(game.intercept(foe))
	var dist: float = foe.node.position.distance_to(game.pilot.position)
	if error < 0.07 and dist < 400.0:
		press("fire")
	if dist > 190.0:
		press("ahead")
	elif dist < 95.0:
		press("back")
	evade()

func fight_boss() -> void:
	if profile == "lazy":
		fight()
		return
	var boss: Dictionary = {}
	for foe in game.enemies:
		if foe.boss: boss = foe
	if boss.is_empty():
		return
	want_power(Power.Mode.WEAPONS if boss.exposed else Power.Mode.SHIELDS)
	var open: bool = boss.exposed
	var error := steer_at(game.intercept(boss) if open else boss.node.position)
	var dist: float = boss.node.position.distance_to(game.pilot.position)
	if error < 0.1 and (open or boss.mode == "enter"):
		press("fire")
	if dist > 175.0:
		press("ahead")
	elif dist < 110.0:
		press("back")
	evade()

# Steer clear of the closest approach of every hostile bolt, rolling through the last-moment ones.
func evade() -> void:
	var push := Vector3.ZERO
	var urgent := false
	var pos: Vector3 = game.pilot.position
	for bolt in game.bolts:
		if not bolt.hostile or bolt.life <= 0.0: continue
		var rel: Vector3 = bolt.node.position - pos
		var vel: Vector3 = bolt.v - game.flight.velocity
		var speed2 := vel.length_squared()
		if speed2 < 1.0: continue
		var t := -rel.dot(vel) / speed2
		if t < 0.0 or t > (1.0 if profile == "expert" else 0.45): continue
		var miss := rel + vel * t
		var d := miss.length()
		if d > 10.0: continue
		var away: Vector3 = -miss / d if d > 0.4 else game.pilot.basis.x
		push += away * ((10.0 - d) / 10.0) * (1.15 - t)
		if t < 0.28 and d < 5.0: urgent = true
	if not push.is_zero_approx():
		strafe(push.normalized())
	if urgent and profile == "expert" and game.flight.energy > 0.3 and game.flight.dodge <= 0.0:
		game.action_pressed("dodge")

func done() -> void:
	release()
	stage = "done"
	print("SMOKE ", "PASS" if failures == 0 else "FAIL", " ticks=",ticks," rendered_frames=",frames)
	game.quit_game(0 if failures == 0 else 1)
