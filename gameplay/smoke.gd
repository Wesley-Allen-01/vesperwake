extends RefCounted

# A deterministic pilot. It plays the live game through its inputs and menus:
# the survey, three waves, the armored boss, defeat by standing still, retry and replay.
# Pass -- --smoke-test [--pilot=expert|novice|lazy] [--capture-dir=/absolute/path] or -- --benchmark.
# Every stage, style, profile and checkpoint is typed, so a typo fails instead of passing.
const Controls = preload("res://gameplay/controls.gd")
const Power = preload("res://gameplay/power.gd")
const Foe = preload("res://gameplay/foe.gd")
const Boss = preload("res://gameplay/boss.gd")
const DT = 1.0 / 60.0
const HELD: Array[StringName] = [Controls.AHEAD, Controls.BACK, Controls.LEFT, Controls.RIGHT, Controls.UP, Controls.DOWN,
	Controls.AIM_L, Controls.AIM_R, Controls.AIM_U, Controls.AIM_D, Controls.FIRE, Controls.BOOST, Controls.ROLL_L, Controls.ROLL_R]

# The pilot's script, in order. `go()` is the only code that changes `stage`.
enum Stage { MENU, SETTINGS, CONTROLS, LAUNCH, LEG1, ASTRAY, LEG2, GATE, FIGHT, BOSS, REPLAY, IDLE, RETRY, DONE }
# What the pilot does with the controls. RELEASED holds nothing on purpose.
enum Style { RELEASED, NAV, AWAY, FIGHT, BOSS }
# EXPERT is the regression run. NOVICE reacts late and never rolls; LAZY only locks and holds fire.
# The other two are balance probes with a declared outcome that must come out the same way.
enum Profile { EXPERT, NOVICE, LAZY }

# One style per stage, applied by go(). A new stage cannot inherit the previous stage's controls.
const STAGE_STYLE = {
	Stage.MENU: Style.RELEASED, Stage.SETTINGS: Style.RELEASED, Stage.CONTROLS: Style.RELEASED,
	Stage.LAUNCH: Style.NAV, Stage.LEG1: Style.NAV, Stage.ASTRAY: Style.AWAY, Stage.LEG2: Style.NAV,
	Stage.GATE: Style.RELEASED, Stage.FIGHT: Style.FIGHT, Stage.BOSS: Style.BOSS,
	Stage.REPLAY: Style.RELEASED, Stage.IDLE: Style.RELEASED, Stage.RETRY: Style.RELEASED, Stage.DONE: Style.RELEASED,
}
const PROFILE_NAMES = {"expert": Profile.EXPERT, "novice": Profile.NOVICE, "lazy": Profile.LAZY}
# The mode the game must end in when the pilot stops. The expert plays on to replay, defeat and retry.
const PROBE_OUTCOME = {Profile.NOVICE: "victory", Profile.LAZY: "defeat"}
const DEFAULT_STAGE_TICKS = 6000
const STAGE_TICKS = {Stage.IDLE: 24000, Stage.FIGHT: 14000, Stage.BOSS: 22000}
# Real seconds a capture waits so fading panels (title, settings, HUD) are fully in.
const SETTLE_TITLE = 4.0
const SETTLE_PANEL = 3.0
const SETTLE_CONTROLS = 2.0
const SETTLE_RESULT = 3.0
const SETTLE_SHORT = 0.5

# One-shot checkpoints. Each fires once per run; `go(Stage.REPLAY)` starts a fresh set.
class Gates:
	var chase := false
	var quiet := false
	var cockpit := false
	var combat := false
	var dense := false
	var tele := false
	var armor := false
	var boss_close := false
	var exposed := false
	var boss_cockpit := false

var game
var capture_dir: String
var benchmark := false
# Tests set this to keep the pilot quiet. The pilot still counts failures and asks the game to quit.
var silent := false
var stage := Stage.MENU
var style := Style.RELEASED
var wait := 0
var wait_until := 0
var pending: String
var queued := []
var previous := 0
var samples := []
var sampling: String
var is_sampling := false
var warmup := 0
var peak_enemies := 0
var peak_bolts := 0
var completed := []
var failures := 0
var ticks := 0
var stage_ticks := 0
var frames := 0
var gates := Gates.new()
var core_open := false
var marks := {}
var boss_start_hp := 0.0
var seen := {}
var seen_velocity := {}
var profile := Profile.EXPERT

# Returns the Profile for a --pilot= value, or -1 when the name is not accepted.
static func parse_profile(text: String) -> int:
	return PROFILE_NAMES.get(text, -1)

static func accepted_profiles() -> String:
	return "|".join(PROFILE_NAMES.keys())

# Ticks a stage may run before the pilot calls it stalled.
static func stage_budget(of: Stage) -> int:
	return STAGE_TICKS.get(of, DEFAULT_STAGE_TICKS)

func start(root) -> void:
	game = root
	var pilot_arg := "expert"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
		if arg == "--benchmark":
			benchmark = true
		if arg == "--no-vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if arg.begins_with("--pilot="):
			pilot_arg = arg.trim_prefix("--pilot=")
	var parsed := parse_profile(pilot_arg)
	if parsed < 0:
		check(false, "unknown pilot profile '%s' (accepted: %s)" % [pilot_arg, accepted_profiles()])
		done()
		return
	profile = parsed as Profile
	if DisplayServer.get_name() == "headless" and (not capture_dir.is_empty() or benchmark):
		check(false, "render diagnostics need a display")
		done()
		return
	if not capture_dir.is_empty():
		check(DirAccess.make_dir_recursive_absolute(capture_dir) == OK, "capture directory")
	game.core_opened.connect(on_core_opened)
	game.core_closed.connect(on_core_closed)
	print("SMOKE start  renderer=", RenderingServer.get_current_rendering_method(),
		" driver=", RenderingServer.get_current_rendering_driver_name(), " adapter=", RenderingServer.get_video_adapter_name(),
		" window=", DisplayServer.window_get_size(), " viewport=", game.get_viewport().get_visible_rect().size,
		" scale=", game.get_viewport().scaling_3d_scale, " vsync=", DisplayServer.window_get_vsync_mode(),
		" settings=", game.controls.settings, " pilot=", Profile.find_key(profile))
	hold("menu", SETTLE_TITLE)

func check(ok: bool, item: String) -> void:
	if not ok:
		failures += 1
		if not silent: push_error("SMOKE failed " + item)
	elif not silent:
		print("SMOKE ok  ", item)

# The boss core opened or closed. The game says so at the moment it happens, so no tick is missed.
func on_core_opened(_foe: Boss) -> void:
	core_open = true
	if not gates.exposed:
		gates.exposed = true
		hold("exposed", SETTLE_SHORT)

func on_core_closed(_foe: Boss) -> void:
	core_open = false

# Logs the game state and, when capturing, saves a PNG named `label` after `settle` real seconds.
# During a benchmark window the capture waits for the window to finish so frame times stay clean.
func hold(label: String, settle: float) -> void:
	if not silent:
		print("SMOKE state  ", label, "  t=", snappedf(game.mission_time,0.01), "  hull=", snappedf(game.hull,0.01),
			"  shield=", snappedf(game.flight.shield,0.01), "  kills=", game.kills)
	if capture_dir.is_empty(): return
	if is_sampling or wait > 0:
		queued.append([label, settle])
		return
	begin_capture(label, settle)

func begin_capture(label: String, settle: float) -> void:
	pending = label
	wait = 5
	wait_until = Time.get_ticks_msec() + int(settle * 1000.0)

# The one place the stage changes. Rejects stages the script does not know and picks the stage's own style.
func go(next: Stage) -> void:
	if not STAGE_STYLE.has(next):
		check(false, "unknown pilot stage " + str(next))
		done()
		return
	if not silent:
		print("SMOKE stage  ", Stage.find_key(stage), " -> ", Stage.find_key(next), "  t=", snappedf(game.mission_time,0.01), "  ticks=", stage_ticks)
	stage = next
	style = STAGE_STYLE[next]
	stage_ticks = 0
	if next == Stage.REPLAY:
		gates = Gates.new()
		core_open = false

func sample(label: String) -> void:
	if not benchmark or label in completed: return
	sampling = label
	is_sampling = true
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
	is_sampling = false
	if not queued.is_empty():
		var next: Array = queued.pop_front()
		begin_capture(next[0], next[1])

func tick(_dt: float) -> void:
	frames += 1
	if stage == Stage.DONE: return
	if wait > 0:
		if wait > 1:
			wait -= 1
		elif Time.get_ticks_msec() >= wait_until:
			wait = 0
			var image: Image = game.get_viewport().get_texture().get_image()
			var file := capture_dir.path_join(pending + ".png")
			check(image.save_png(file) == OK, "capture " + file + " " + str(image.get_size()))
			if not queued.is_empty():
				var next: Array = queued.pop_front()
				begin_capture(next[0], next[1])
		return
	if is_sampling:
		record()
		advance()
		return
	for substep in (40 if capture_dir.is_empty() else 6):
		ticks += 1
		stage_ticks += 1
		if failures > 0 or ticks > 90000 or stage_ticks > stage_budget(stage):
			check(false, "pilot stalled at " + Stage.find_key(stage) + ", mode " + game.mode + ", phase_time " + str(snappedf(game.phase_time, 0.1)))
			done()
			return
		run_stage()
		if stage == Stage.DONE: return
		if wait > 0 or is_sampling: return
		advance()
		if wait > 0 or is_sampling: return

func advance() -> void:
	drive()
	game.step(DT)

# A balance probe stops at the first ending and must match the outcome declared for its profile.
func end_probe() -> void:
	if not silent:
		print("SMOKE balance  pilot=", Profile.find_key(profile), "  outcome=", game.mode, "  stage=", Stage.find_key(stage), "  t=", snappedf(game.mission_time, 1.0),
			"  hull=", snappedf(game.hull, 0.01), "  kills=", game.kills, "  boss=", game.enemies.map(func(e: Foe): return snappedf(e.hp, 1.0)),
			"  hits=", game.stats.hits, "  fired=", game.stats.fired, "  exposures=", game.stats.exposures)
	check(game.mode == PROBE_OUTCOME[profile], "pilot %s ends in %s (got %s)" % [Profile.find_key(profile), PROBE_OUTCOME[profile], game.mode])
	done()

func run_stage() -> void:
	if profile != Profile.EXPERT and (game.mode == "victory" or game.mode == "defeat"):
		end_probe()
		return
	match stage:
		Stage.MENU:
			check(game.mode == "menu", "title")
			game.choose(1)
			hold("settings", SETTLE_PANEL)
			go(Stage.SETTINGS)
		Stage.SETTINGS:
			game.choose(0)
			check(game.mapping and game.menu_items().size() == 8, "input bindings panel")
			hold("controls", SETTLE_CONTROLS)
			go(Stage.CONTROLS)
		Stage.CONTROLS:
			game.back()
			game.back()
			game.choose(0)
			check(game.mode == "flight", "launch")
			check(game.leg == 0 and game.beacon.visible, "first beacon placed")
			hold("launch", SETTLE_PANEL)
			go(Stage.LAUNCH)
		Stage.LAUNCH:
			if game.mission_time >= 1.3:
				check(game.pilot.position.z < -60.0, "flight responds to thrust")
				game.action_pressed(Controls.DRIFT)
				game.action_pressed(Controls.POWER)
				game.action_pressed(Controls.DODGE)
				check(game.flight.drift and game.flight.power == Power.Mode.ENGINES and game.flight.dodge > 0.0, "drift, power, evade")
				game.action_pressed(Controls.DRIFT)
				game.back()
				check(game.mode == "paused", "pause")
				game.choose(0)
				go(Stage.LEG1)
		Stage.LEG1:
			if game.mission_time >= 4.5 and not gates.chase:
				gates.chase = true
				hold("chase", SETTLE_SHORT)
			if game.mission_time >= 5.0 and not gates.quiet:
				gates.quiet = true
				sample("quiet")
			if game.mission_time >= 7.0 and not gates.cockpit:
				gates.cockpit = true
				game.action_pressed(Controls.VIEW)
				check(game.cockpit and game.cockpit_view.visible and not game.exterior.visible, "cockpit")
				hold("cockpit", SETTLE_SHORT)
			if game.leg >= 1:
				check(game.mission_time > 10.0, "survey takes flying time")
				if game.cockpit:
					game.action_pressed(Controls.VIEW)
				hold("beacon", SETTLE_SHORT)
				go(Stage.ASTRAY)
		Stage.ASTRAY:
			if game.guide:
				check(game.message.contains("Off course") and game.hud_data().objective.contains("Kestrels"), "off-course guidance")
				game.hud._msg_age = 9.0
				game.announce(game.message, 3.2)
				check(game.hud._msg_age < 0.5, "a repeated message is shown again")
				go(Stage.LEG2)
		Stage.LEG2:
			if game.leg >= 3:
				check(game.gate_timer > 0.0 and game.stats.auto_scans == 0, "gate opens after a flown survey")
				marks.gate = game.mission_time
				hold("gate", SETTLE_SHORT)
				go(Stage.GATE)
		Stage.GATE:
			if game.mode == "combat":
				check(game.enemies.size() == 3 and game.wave == 1, "first wave emerges")
				game.action_pressed(Controls.TARGET)
				check(game.locked, "target lock")
				game.action_pressed(Controls.TARGET)
				check(not game.locked, "lock release")
				go(Stage.FIGHT)
		Stage.FIGHT:
			if game.phase_time >= 3.0 and not gates.combat:
				gates.combat = true
				hold("combat", SETTLE_SHORT)
			if ((game.bolts.size() >= 4 and game.enemies.size() >= 2) or game.phase_time >= 14.0) and not gates.dense:
				gates.dense = true
				sample("dense")
			if game.mode == "boss":
				check(game.evolved and game.kills == game.MISSION_SIZE, "eliminations and evolution")
				check(game.hull > 0.3, "hull survived the swarm")
				marks.boss = game.mission_time
				var boss: Boss = game.current_boss()
				boss_start_hp = boss.hp
				hold("boss", SETTLE_SHORT)
				go(Stage.BOSS)
		Stage.BOSS:
			var boss: Boss = game.current_boss()
			if boss:
				if boss.state == Boss.State.TELEGRAPH and not gates.tele:
					gates.tele = true
					sample("boss")
				if boss.state != Boss.State.ENTER and not gates.armor:
					gates.armor = true
					check(boss.hp >= boss_start_hp - 120.0 and not core_open and game.stats.deflected > 0, "armor deflects fire hp=%s start=%s deflected=%s" % [boss.hp, boss_start_hp, game.stats.deflected])
				if boss.state != Boss.State.ENTER and not gates.boss_close and not game.cockpit \
						and boss.node.position.distance_to(game.pilot.position) < 135.0:
					gates.boss_close = true
					hold("boss-close", SETTLE_SHORT)
				if core_open and gates.exposed and not gates.boss_cockpit and not game.cockpit:
					gates.boss_cockpit = true
					game.action_pressed(Controls.VIEW)
					hold("boss-cockpit", SETTLE_SHORT)
				if not core_open and gates.exposed and game.cockpit:
					game.action_pressed(Controls.VIEW)
			if game.mode == "victory":
				var stats: Dictionary = game.stats
				check(game.hull > 0.0 and game.enemies.is_empty(), "victory")
				var plates := Boss.stages.size()
				check(stats.exposures >= plates and stats.ruptures == plates - 1, "all %d plates exposed" % plates)
				check(stats.telegraphs >= 8, "telegraphed attacks")
				var total: float = game.mission_time
				check(total >= 100.0 and total <= 420.0, "mission lasts minutes: " + str(snappedf(total, 1.0)) + "s")
				print("SMOKE timing  survey=", snappedf(marks.gate, 1.0), "s  swarm=", snappedf(marks.boss - marks.gate, 1.0),
					"s  boss=", snappedf(total - marks.boss, 1.0), "s  total=", snappedf(total, 1.0), "s  dodged_by_evade=", stats.dodged)
				hold("victory", SETTLE_RESULT)
				go(Stage.REPLAY)
			elif game.mode == "defeat":
				check(false, "autopilot lost the boss fight")
		Stage.REPLAY:
			game.hud._drift_t = 99.0
			game.hud._evo_t = 99.0
			game.hud._cam_t = 99.0
			check(game.evolved and art_evolution(game.exterior) > 0.0, "the finished run left the ship evolving")
			game.choose(0)
			check(game.mode == "flight" and not game.evolved and game.kills == 0 and game.leg == 0 and game.stats.telegraphs == 0, "replay reset")
			check(art_evolution(game.exterior) == 0.0 and art_evolution(game.cockpit_view) == 0.0, "replay opens with unevolved ship art")
			check(game.barrel == 1 and game.rng.state == fresh_rng_state(), "replay starts weapons and rng from their seed")
			check(game.hud._msg == "Kestrel flight, clear to launch." and game.hud._msg_age < 0.5, "launch line shows again after a replay")
			check(game.hud._drift_t >= 99.0 and game.hud._evo_t >= 99.0 and game.hud._cam_t >= 99.0, "restart plays no toggle pulse")
			go(Stage.IDLE)
		Stage.IDLE:
			if stage_ticks % 600 == 0:
				print("SMOKE idle t=", snappedf(game.mission_time,1.0), " phase=", game.phase, " hull=", snappedf(game.hull,0.01), " shield=", snappedf(game.flight.shield,0.01), " enemies=", game.enemies.size(), " leg=", game.leg, " autos=", game.stats.auto_scans, " fired=", game.stats.fired, " hits=", game.stats.hits, " vel=", game.flight.velocity.length(), " hp=", game.enemies.map(func(e: Foe): return snappedf(e.hp,0.1)))
			if game.mode == "defeat":
				check(game.hull == 0.0 and game.kills == 0, "defeat for a pilot who never acts")
				check(game.stats.auto_scans >= 1 and game.stats.guided >= 1, "stalled pilot is guided then carried to the gate")
				hold("defeat", SETTLE_RESULT)
				go(Stage.RETRY)
		Stage.RETRY:
			game.choose(0)
			check(game.mode == "flight" and game.hull == 1.0 and game.enemies.is_empty() and game.leg == 0 and not game.guide, "retry")
			check(not game.message.is_empty(), "the retried run has a launch message")
			game.back()
			game.choose(3)
			check(game.mode == "menu" and game.message.is_empty() and game.message_time == 0.0, "return to title clears the last message")
			done()
		_:
			check(false, "pilot stage has no handler: " + str(stage))
			done()

# -- pilot --------------------------------------------------------------

func art_evolution(ship: Node3D) -> float:
	return game.models.art_of(ship).ev

func fresh_rng_state() -> int:
	var probe := RandomNumberGenerator.new()
	probe.seed = game.RNG_SEED
	return probe.state

func press(action: StringName, strength := 1.0) -> void:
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
	press(Controls.AIM_R, steer.x)
	press(Controls.AIM_L, -steer.x)
	press(Controls.AIM_D, steer.y)
	press(Controls.AIM_U, -steer.y)
	return look.angle_to(Vector3.FORWARD)

func strafe(world_dir: Vector3, amount := 1.0) -> void:
	var local: Vector3 = game.pilot.basis.inverse() * world_dir
	press(Controls.RIGHT if local.x > 0.0 else Controls.LEFT, absf(local.x) * amount)
	press(Controls.UP if local.y > 0.0 else Controls.DOWN, absf(local.y) * amount)

# Where to aim at a foe, worked out from what the pilot sees: its position now and how far it moved
# since the last tick. This is deliberately not the game's own intercept(), so a change to the
# game's lead math shows up as missed shots instead of moving the pilot's aim with it.
func observe_foes() -> void:
	for foe: Foe in game.enemies:
		var node := foe.node
		var id := node.get_instance_id()
		if seen.has(id):
			seen_velocity[id] = (node.position - seen[id]) / DT
		seen[id] = node.position

func lead_at(foe: Foe) -> Vector3:
	var node := foe.node
	var velocity: Vector3 = seen_velocity.get(node.get_instance_id(), Vector3.ZERO)
	var diff: Vector3 = node.position - game.pilot.position
	var a: float = game.SHOT_SPEED * game.SHOT_SPEED - velocity.length_squared()
	var b := diff.dot(velocity)
	var travel := (b + sqrt(maxf(0.0, b * b + a * diff.length_squared()))) / maxf(1.0, a)
	return node.position + velocity * minf(travel, 2.0)

func valid_style() -> bool:
	return Style.values().has(style)

func drive() -> void:
	release()
	if not valid_style():
		check(false, "unknown pilot style " + str(style))
		return
	if not game.flying():
		return
	observe_foes()
	match style:
		Style.RELEASED: pass
		Style.NAV: fly_to(game.BEACONS[mini(game.leg, 2)].pos)
		Style.AWAY:
			var spot: Vector3 = game.BEACONS[game.leg].pos
			var out: Vector3 = (game.pilot.position - spot).normalized()
			steer_at(game.pilot.position + out * 600.0)
			press(Controls.AHEAD)
		Style.FIGHT: fight()
		Style.BOSS: fight_boss()

func fly_to(spot: Vector3) -> void:
	var dist: float = game.pilot.position.distance_to(spot)
	var error := steer_at(spot)
	if error < 0.6 and dist > 150.0:
		press(Controls.AHEAD)
		if dist > 500.0 and game.flight.energy > 0.6 and error < 0.2:
			press(Controls.BOOST)

func want_power(wanted: Power.Mode) -> void:
	if game.flight.power != wanted:
		game.action_pressed(Controls.POWER)

func fight() -> void:
	if profile == Profile.LAZY:
		if not game.locked:
			game.action_pressed(Controls.TARGET)
		press(Controls.FIRE)
		return
	want_power(Power.Mode.WEAPONS)
	var foe: Foe = game.target if game.target else game.nearest_target(true)
	if not foe:
		return
	var error := steer_at(lead_at(foe))
	var dist: float = foe.node.position.distance_to(game.pilot.position)
	if error < 0.07 and dist < 400.0:
		press(Controls.FIRE)
	if dist > 190.0:
		press(Controls.AHEAD)
	elif dist < 95.0:
		press(Controls.BACK)
	evade()

func fight_boss() -> void:
	if profile == Profile.LAZY:
		fight()
		return
	var boss: Boss = game.current_boss()
	if not boss:
		return
	want_power(Power.Mode.WEAPONS if core_open else Power.Mode.SHIELDS)
	var error := steer_at(lead_at(boss) if core_open else boss.node.position)
	var dist: float = boss.node.position.distance_to(game.pilot.position)
	if error < 0.1 and (core_open or boss.state == Boss.State.ENTER):
		press(Controls.FIRE)
	if dist > 175.0:
		press(Controls.AHEAD)
	elif dist < 110.0:
		press(Controls.BACK)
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
		if t < 0.0 or t > (1.0 if profile == Profile.EXPERT else 0.45): continue
		var miss := rel + vel * t
		var d := miss.length()
		if d > 10.0: continue
		var away: Vector3 = -miss / d if d > 0.4 else game.pilot.basis.x
		push += away * ((10.0 - d) / 10.0) * (1.15 - t)
		if t < 0.28 and d < 5.0: urgent = true
	if not push.is_zero_approx():
		strafe(push.normalized())
	if urgent and profile == Profile.EXPERT and game.flight.energy > 0.3 and game.flight.dodge <= 0.0:
		game.action_pressed(Controls.DODGE)

func done() -> void:
	release()
	go(Stage.DONE)
	if not silent:
		print("SMOKE ", "PASS" if failures == 0 else "FAIL", " ticks=",ticks," rendered_frames=",frames)
	game.quit_game(0 if failures == 0 else 1)
