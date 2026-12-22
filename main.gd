extends Node3D

const Controls = preload("res://gameplay/controls.gd")
const Effects = preload("res://gameplay/effects.gd")
const Smoke = preload("res://gameplay/smoke.gd")
const MenuNav = preload("res://gameplay/menu_nav.gd")
const MenuInputTest = preload("res://gameplay/menu_input_test.gd")
const Hints = preload("res://gameplay/hints.gd")
const Flight = preload("res://gameplay/flight.gd")
const ScoreCatalog = preload("res://sound/score_catalog.gd")
const Power = preload("res://gameplay/power.gd")
const Models = preload("res://art/models.gd")

## Game events the HUD animates from. Emitted where the change happens, never inferred from snapshots.
signal message_posted(text: String, duration: float)
signal drift_toggled
signal view_toggled
signal evolved_gained

const DEFAULT_HANDLING = "v01"
# The boss core opens when a plate breaks its seal and closes when time runs out or the plate is shattered.
signal core_opened(foe: Dictionary)
signal core_closed(foe: Dictionary)
const FLIGHT_TIME = 17.0
const MISSION_SIZE = 6
const SHOT_SPEED = 540.0
# The opening is a survey: three beacons across the star system. The last one is the Veil gate.
const BEACONS = [
	{"name":"Lantern Ring", "pos":Vector3(330, 120, -1700), "brief":"Survey the Lantern Ring"},
	{"name":"Drift Spire", "pos":Vector3(-520, 300, -3250), "brief":"Survey the Drift Spire"},
	{"name":"Veil Gate", "pos":Vector3(90, 180, -4700), "brief":"Approach the Veil Gate"}
]
const SCAN_RADIUS = 95.0
const SCAN_TIME = 1.4
const ASTRAY = 420.0
const GUIDE_AFTER = 30.0
const LEG_TIMEOUT = 60.0
const BOSS_HP = 2100.0
const BOSS_FLOORS = [1400.0, 700.0, 0.0]
const BOSS_CYCLES = [["lance","curtain"], ["lance","fan","curtain"], ["curtain","lance","fan","lance"]]
const EXPOSURE = [7.5, 7.0, 6.5]
const DECK = AABB(Vector3(-25, -23, -36), Vector3(50, 18.5, 271))
const RNG_SEED = 21037
# Per-run state and its starting value. reset_scene() applies every row, so a fresh run never inherits the last one.
const RUN_DEFAULTS = {
	"cockpit":false, "evolved":false, "hull":1.0, "aim":Vector3.FORWARD, "mouse":Vector2.ZERO,
	"shake":0.0, "hurt":0.0, "message":"", "message_time":0.0, "mission_time":0.0,
	"fire_delay":0.0, "barrel":1, "shard_time":0.0, "next_wave":-1.0, "kills":0, "wave":0,
	"location_warning":0.0, "ally_delay":1.0, "leg":0, "leg_time":0.0, "leg_start":1.0, "scan":0.0,
	"guide":false, "guide_note":0.0, "briefed":false, "gate_timer":-1.0, "ending":0.0,
	"stats":{"telegraphs":0, "dodged":0, "exposures":0, "ruptures":0, "deflected":0, "auto_scans":0, "guided":0, "fired":0, "hits":0},
}
const CAPTURE = Input.MOUSE_MODE_CAPTURED
const VISIBLE = Input.MOUSE_MODE_VISIBLE

var controls := Controls.new()
var nav := MenuNav.new()
var pad_note := ""
var pad_note_t := 0.0
var fx := Effects.new()
var speed_blur := ColorRect.new()
var camera := Camera3D.new()
var pilot := Node3D.new()
var exterior: Node3D
var cockpit_view: Node3D
var world
var models := Models.new()
var hud
var score
var smoke
var quitting := false
var mode := "menu"
var phase := "menu"
var options_from := "menu"
var mapping := false
var selected := 0
var clock := 0.0
var mission_time := 0.0
var phase_time := 0.0
var message := ""
var message_time := 0.0
var hull := 1.0
var cockpit := false
var evolved := false
var flight: Flight
var mouse := Vector2.ZERO
var aim := Vector3.FORWARD
var shake := 0.0
var hurt := 0.0
var fire_delay := 0.0
var barrel := 1
var kills := 0
var wave := 0
var locked := false
var target := {}
var enemies := []
var wing := []
var bolts := []
var obstacles := []
var shard: Node3D
var shard_time := 0.0
var ally_delay := 1.0
var world_paused := false
var rng := RandomNumberGenerator.new()
var last_input_pad := false
var next_wave := -1.0
var autopause := true
var location_warning := 0.0
var leg := 0
var leg_time := 0.0
var leg_start := 1.0
var scan := 0.0
var guide := false
var guide_note := 0.0
var briefed := false
var gate_timer := -1.0
var ending := 0.0
var stats := {}
var beacon := Node3D.new()
var beacon_ring := Node3D.new()
var beacon_beam := MeshInstance3D.new()
var beacon_mat := StandardMaterial3D.new()
var beam_mat := StandardMaterial3D.new()
var line_mesh := BoxMesh.new()

func handling_name() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--handling="):
			return arg.trim_prefix("--handling=")
	return DEFAULT_HANDLING

func load_flight(name: String) -> Flight:
	var tuning = load("res://gameplay/handling/flight_%s.tres" % name)
	if not tuning is Flight.Tuning:
		push_error("Unknown --handling=%s, using %s" % [name, DEFAULT_HANDLING])
		name = DEFAULT_HANDLING
		tuning = load("res://gameplay/handling/flight_%s.tres" % name)
	print("HANDLING ", name)
	var f := Flight.new(tuning)
	f.boost_started.connect(func(): cue(ScoreCatalog.Cue.BOOST))
	return f

func _ready() -> void:
	get_tree().auto_accept_quit = false
	flight = load_flight(handling_name())
	rng.seed = RNG_SEED
	# The two views of the player's ship come first: if the factory rejects either, nothing else is built.
	var views := new_ships_for_views()
	if views.is_empty():
		push_error("main.gd: the player's ship could not be built; quitting")
		abandon_startup()
		get_tree().quit(1)
		return
	exterior = views[0]
	cockpit_view = views[1]
	world = component("res://art/world.gd")
	if world:
		add_child(world)
		if world.has_method("get_obstacles"):
			obstacles = world.get_obstacles()
	add_child(fx)
	build_beacon()
	var overlay := CanvasLayer.new()
	overlay.layer = 0
	add_child(overlay)
	overlay.add_child(speed_blur)
	speed_blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	speed_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
		shader_type canvas_item;
		uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
		void fragment() {
			vec2 radial = SCREEN_UV - vec2(0.5);
			vec2 tap = radial * dot(radial, radial) * 0.024;
			vec3 color = textureLod(scene, SCREEN_UV, 0.0).rgb;
			for(int i=1; i<5; i++) {
				color += textureLod(scene, SCREEN_UV - float(i) * tap, 0.0).rgb;
			}
			COLOR = vec4(color * 0.2, 1.0);
		}
	"""
	var material := ShaderMaterial.new()
	material.shader = shader
	speed_blur.material = material
	speed_blur.visible = false
	add_child(pilot)
	pilot.add_child(exterior)
	camera.fov = 63.0
	camera.near = 0.055
	camera.far = 24000.0
	add_child(camera)
	camera.make_current()
	camera.add_child(cockpit_view)
	cockpit_view.visible = false
	hud = component("res://ui/hud.gd")
	if hud:
		add_child(hud)
		if hud.has_signal("item_chosen"):
			hud.item_chosen.connect(choose)
		if hud.has_signal("item_hovered"):
			hud.item_hovered.connect(hover)
		if hud.has_method("post_message"):
			message_posted.connect(hud.post_message)
			drift_toggled.connect(hud.pulse_drift)
			view_toggled.connect(hud.pulse_view)
			evolved_gained.connect(hud.pulse_evolved)
	score = component("res://sound/score.gd")
	if score:
		add_child(score)
	enter_menu()
	var args := OS.get_cmdline_user_args()
	if args.has("--smoke-test") or args.has("--benchmark") or args.has("--menu-input-test"):
		controls.persist = false
	nav.device = "pad" if not Input.get_connected_joypads().is_empty() else "kbm"
	last_input_pad = nav.device == "pad"
	Input.joy_connection_changed.connect(on_pad_changed)
	if args.has("--menu-input-test"):
		autopause = false
		var tester := MenuInputTest.new()
		add_child(tester)
		tester.start(self)
		return
	if args.has("--smoke-test") or args.has("--benchmark"):
		autopause = false
		smoke = Smoke.new()
		smoke.start(self)

func glow_material(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0, alpha)
	mat.disable_ambient_light = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat

func build_beacon() -> void:
	beacon_mat = glow_material(Effects.ICE)
	beam_mat = glow_material(Effects.ICE, 0.3)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.94
	torus.outer_radius = 1.0
	torus.rings = 64
	torus.ring_segments = 6
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.material_override = beacon_mat
	ring.rotation.x = PI * 0.5
	ring.scale = Vector3.ONE * 44.0
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon_ring.add_child(ring)
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	core.mesh = sphere
	core.material_override = beacon_mat
	core.scale = Vector3.ONE * 5.0
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon_ring.add_child(core)
	beacon.add_child(beacon_ring)
	var column := CylinderMesh.new()
	column.top_radius = 2.2
	column.bottom_radius = 2.2
	column.height = 900.0
	column.radial_segments = 10
	column.rings = 1
	beacon_beam.mesh = column
	beacon_beam.material_override = beam_mat
	beacon_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(beacon_beam)
	beacon.visible = false
	add_child(beacon)
	line_mesh.size = Vector3.ONE

func place_beacon() -> void:
	if leg >= BEACONS.size():
		return
	var spot: Vector3 = BEACONS[leg].pos
	var from: Vector3 = BEACONS[leg - 1].pos if leg > 0 else Vector3.ZERO
	beacon.position = spot
	beacon_ring.basis = look_basis((spot - from).normalized())
	var tint := Effects.ICE if leg < 2 else Effects.SOLAR
	beacon_mat.albedo_color = Color(tint.r * 2.0, tint.g * 2.0, tint.b * 2.0, 1.0)
	beam_mat.albedo_color = Color(tint.r * 2.0, tint.g * 2.0, tint.b * 2.0, 0.3)
	beacon_beam.visible = true
	beacon.visible = true

func component(path: String):
	if ResourceLoader.exists(path):
		return load(path).new()
	push_warning("No component at " + path)
	return null

# A ship from the factory, or null (with an error logged) when it rejects the build.
func new_ship(kind: Models.ShipKind) -> Node3D:
	return models.make_ship(kind)

# Builds `count` ships of one kind or none: a failure frees the ones already built.
func new_ships(kind: Models.ShipKind, count: int) -> Array[Node3D]:
	var ships: Array[Node3D] = []
	for i in count:
		var ship := new_ship(kind)
		if ship == null:
			for built in ships:
				built.free()
			return []
		ships.append(ship)
	return ships

# Stops a game that could not build its ships: no frame or input callback runs, and the nodes
# its field initializers created, which were never attached, are freed.
func abandon_startup() -> void:
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)
	# Exactly the nodes this script creates in its field initializers.
	for owned in [fx, speed_blur, camera, pilot, beacon, beacon_ring, beacon_beam]:
		if is_instance_valid(owned) and owned.get_parent() == null:
			owned.free()

# The exterior ship and the cockpit, or an empty array if either cannot be built.
func new_ships_for_views() -> Array[Node3D]:
	var exterior_ship := new_ship(Models.ShipKind.PLAYER)
	if exterior_ship == null:
		return []
	var cockpit_ship := new_ship(Models.ShipKind.COCKPIT)
	if cockpit_ship == null:
		exterior_ship.free()
		return []
	return [exterior_ship, cockpit_ship]

func animate(node: Node3D, thrust: float, bonded: bool) -> void:
	models.animate_ship(node, thrust, bonded, clock)

func cue(kind: ScoreCatalog.Cue) -> void:
	cue_at(kind, pilot.position)

func cue_at(kind: ScoreCatalog.Cue, pos: Vector3) -> void:
	if score:
		score.play_fx(kind, pos)

func announce(text: String, duration := 3.5) -> void:
	message = text
	message_time = duration
	message_posted.emit(text, duration)

func flying() -> bool:
	return mode in ["flight","combat","boss"]

func menu_items() -> Array:
	match mode:
		"menu": return ["Launch mission", "Settings", "Quit"]
		"paused": return ["Resume", "Settings", "Restart mission", "Main menu"]
		"victory": return ["Replay mission", "Main menu"]
		"defeat": return ["Retry mission", "Main menu"]
		"options":
			if mapping:
				return controls.rows()
			var s := controls.settings
			return ["Controls", "Aim speed    %d%%" % roundi(s.sensitivity * 100.0),
				"Shake    " + ("On" if s.shake else "Off"), "Motion blur    " + ("On" if s.blur else "Off"),
				"Flashes    " + ("On" if s.flashes else "Off"), "Back"]
	return []

func set_mode(next: String) -> void:
	var was_flying := flying()
	mode = next
	selected = 0
	mouse = Vector2.ZERO
	nav.reset_stick()
	if was_flying != flying():
		# Buttons still held across the switch must not act in the other context.
		for action in Controls.BUTTONS:
			Input.action_release(action)
	Input.mouse_mode = CAPTURE if flying() and not smoke else VISIBLE
	var paused := mode == "paused" or (mode == "options" and options_from == "paused")
	if world and paused != world_paused:
		world_paused = paused
		world.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT

func change_phase(next: ScoreCatalog.Phase) -> void:
	phase = ScoreCatalog.Phase.find_key(next).to_lower()
	phase_time = 0.0
	set_mode(phase)
	if score:
		score.set_phase(next)

func hover(index: int) -> void:
	# Hover only follows a mouse that really moved, so pad-time jitter cannot steal the focus.
	if nav.device != "kbm":
		return
	if not controls.is_capturing() and index >= 0 and index < menu_items().size():
		selected = index

func choose(index: int) -> void:
	var rows := menu_items()
	if index < 0 or index >= rows.size() or controls.is_capturing():
		return
	cue(ScoreCatalog.Cue.UI)
	match mode:
		"menu":
			if index == 0: launch()
			elif index == 1: options()
			else: quit_game()
		"paused":
			if index == 0: set_mode(phase)
			elif index == 1: options()
			elif index == 2: launch()
			else: enter_menu()
		"defeat","victory":
			if index == 0: launch()
			else: enter_menu()
		"options":
			if mapping:
				if index == rows.size() - 1:
					mapping = false
					selected = 0
				elif index == rows.size() - 2:
					controls.reset_controls()
				elif index == rows.size() - 3:
					controls.next_page()
					selected = 0
				else:
					controls.begin_capture(controls.id_on_page(index))
				return
			if index == 0:
				mapping = true
				controls.page = 0
				selected = 0
			elif index == 1:
				controls.settings.sensitivity += 0.25
				if controls.settings.sensitivity > 2.0:
					controls.settings.sensitivity = 0.5
			elif index == rows.size() - 1:
				set_mode(options_from)
			else:
				var key: String = ["shake","blur","flashes"][index - 2]
				controls.settings[key] = not controls.settings[key]
			controls.save()

func options() -> void:
	options_from = mode
	mapping = false
	set_mode("options")

func back() -> void:
	if flying():
		set_mode("paused")
	elif mode == "options":
		if mapping:
			mapping = false
			selected = 0
		else:
			set_mode(options_from)
	elif mode == "paused":
		set_mode(phase)
	elif mode == "victory" or mode == "defeat":
		enter_menu()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		nav.reset_stick()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and autopause and flying():
		set_mode("paused")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()

# Silence audio and give the mixer a few frames to drop its playbacks so exit is clean.
func quit_game(code := 0) -> void:
	if quitting: return
	quitting = true
	if score: score.shutdown()
	for i in 4:
		await get_tree().process_frame
	get_tree().quit(code)

func _input(event: InputEvent) -> void:
	var command := nav.feed(event)
	last_input_pad = nav.device == "pad"
	if controls.is_capturing():
		# Capture has priority over menu navigation, so A, B and the sticks can be bound.
		if controls.capture(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if flying() and not smoke:
			mouse = (mouse + event.screen_relative * 0.005 * controls.settings.sensitivity).limit_length()
		return
	if flying():
		if command == "pause":
			back()
			get_viewport().set_input_as_handled()
		elif event.is_pressed() and not event.is_echo():
			for action in Controls.DISCRETE:
				if event.is_action_pressed(action):
					action_pressed(action)
					break
		return
	if command != "":
		menu_command(command)
		get_viewport().set_input_as_handled()
	elif event.is_pressed() and not event.is_echo() and not (event is InputEventMouseButton):
		get_viewport().set_input_as_handled()

# One menu command from keyboard, pad or stick repeat. Controllers and keys share this path.
func menu_command(command: String) -> void:
	var count := menu_items().size()
	match command:
		"up", "down":
			if count > 0:
				selected = posmod(selected + (1 if command == "down" else -1), count)
		"accept":
			choose(selected)
		"cancel", "pause":
			back()

func on_pad_changed(id: int, connected: bool) -> void:
	nav.forget_pad(id)
	var remaining := Input.get_connected_joypads().filter(func(j): return j != id or connected)
	if connected:
		nav.set_device("pad")
		last_input_pad = true
		pad_note = "CONTROLLER CONNECTED"
	else:
		pad_note = "CONTROLLER DISCONNECTED"
		if remaining.is_empty():
			nav.set_device("kbm")
			last_input_pad = false
			if flying() and autopause:
				set_mode("paused")
				announce("Controller disconnected.", 3.0)
	pad_note_t = 4.0

# Controller labels for the flight controls card, from the live bindings.
func pad_keys() -> Array:
	return Hints.pad_entries(controls)

func action_pressed(action: StringName) -> void:
	match action:
		Controls.DRIFT:
			flight.drift = not flight.drift
			drift_toggled.emit()
			announce("Inertial drift" if flight.drift else "Flight assist engaged", 1.5)
		Controls.VIEW:
			cockpit = not cockpit
			view_toggled.emit()
			exterior.visible = not cockpit
			cockpit_view.visible = cockpit
		Controls.POWER:
			flight.cycle_power()
			announce(Power.announcement(flight.power), 1.4)
		Controls.TARGET:
			locked = not locked and not enemies.is_empty()
			if locked:
				target = nearest_target(true)
			announce("Tracking target" if locked else "Manual tracking", 1.3)
		Controls.DODGE:
			if flight.try_evade(Input.get_axis(Controls.LEFT, Controls.RIGHT), Input.get_axis(Controls.DOWN, Controls.UP), pilot.basis):
				cue(ScoreCatalog.Cue.BOOST)

func reset_scene() -> void:
	for enemy in enemies:
		enemy.node.queue_free()
		if enemy.line:
			enemy.line.queue_free()
	for ally in wing:
		ally.queue_free()
	if shard:
		shard.queue_free()
		shard = null
	enemies.clear()
	wing.clear()
	bolts.clear()
	fx.clear()
	target = {}
	pilot.transform = Transform3D.IDENTITY
	exterior.rotation = Vector3.ZERO
	exterior.visible = true
	cockpit_view.visible = false
	locked = false
	flight.reset()
	# A run's state is rebuilt from RUN_DEFAULTS, so a new per-run field only needs a row there.
	for field in RUN_DEFAULTS:
		var value = RUN_DEFAULTS[field]
		set(field, value.duplicate(true) if value is Dictionary or value is Array else value)
	rng.seed = RNG_SEED
	models.reset_ship(exterior, evolved)
	models.reset_ship(cockpit_view, evolved)
	beacon.visible = false
	camera.fov = 63.0

func enter_menu() -> void:
	reset_scene()
	change_phase(ScoreCatalog.Phase.MENU)
	update_camera(0.0)

func launch() -> void:
	# Build the wingmen before anything changes, so a rejected ship leaves the game where it was.
	var allies := new_ships(Models.ShipKind.PLAYER, 2)
	if allies.is_empty():
		push_error("main.gd: cannot launch, a wingman could not be built")
		return
	reset_scene()
	change_phase(ScoreCatalog.Phase.FLIGHT)
	flight.launch()
	for side in [-1, 1]:
		var ally := allies[0 if side < 0 else 1]
		ally.scale = Vector3.ONE * 0.79
		add_child(ally)
		ally.position = Vector3(side * 18.0, 4, -27)
		wing.append(ally)
	update_camera(0.0)
	cue(ScoreCatalog.Cue.LAUNCH)
	announce("Kestrel flight, clear to launch.", 3.6)
	place_beacon()
	leg_start = pilot.position.distance_to(BEACONS[0].pos)

func _physics_process(dt: float) -> void:
	if not smoke:
		step(dt)

func _process(dt: float) -> void:
	if smoke:
		smoke.tick(dt)
	pad_note_t = maxf(0.0, pad_note_t - dt)
	if not flying() and not controls.is_capturing():
		var repeat := nav.tick(dt)
		if repeat != "":
			menu_command(repeat)
	selected = clampi(selected, 0, maxi(0, menu_items().size() - 1))
	if mode != "paused" and not (mode == "options" and options_from == "paused"):
		clock += dt
		if phase == "menu":
			animate(exterior, 0.22, false)
		if flying():
			animate(exterior, flight.throttle, evolved)
			if cockpit: animate(cockpit_view, flight.throttle, evolved)
			for ally in wing: animate(ally, maxf(0.36, flight.throttle), false)
			for enemy in enemies: animate(enemy.node, 1.0 if enemy.exposed else 0.7, enemy.exposed)
			pulse_beacon()
		update_camera(dt)
	if hud:
		hud.present(hud_data())

func step(dt: float) -> void:
	if not flying(): return
	mission_time += dt
	phase_time += dt
	message_time = maxf(0.0, message_time - dt)
	fire_delay -= dt
	hurt = maxf(0.0, hurt - dt)
	shake = move_toward(shake, 0.0, dt * 1.9)
	fx.flashes = controls.settings.flashes
	fx.step(dt)
	fly(dt)
	if not flying(): return
	mission(dt)
	if not flying(): return
	update_squad(dt)
	update_enemies(dt)
	if not flying(): return
	if not locked or target.is_empty(): target = nearest_target(locked)
	if Input.is_action_pressed(Controls.FIRE) and fire_delay <= 0.0:
		shoot()
	move_bolts(dt)

func fly(dt: float) -> void:
	var cmd := Flight.Command.new()
	var pad := Input.get_vector(Controls.AIM_L, Controls.AIM_R, Controls.AIM_U, Controls.AIM_D)
	cmd.steer = (pad * controls.settings.sensitivity + mouse).limit_length()
	mouse *= exp(-dt * 3.65)
	cmd.roll = Input.get_axis(Controls.ROLL_R, Controls.ROLL_L)
	if locked and not target.is_empty():
		cmd.lock_point = intercept(target)
	cmd.move = Vector3(Input.get_axis(Controls.LEFT, Controls.RIGHT), Input.get_axis(Controls.DOWN, Controls.UP), Input.get_axis(Controls.AHEAD, Controls.BACK)).limit_length()
	cmd.boost = Input.is_action_pressed(Controls.BOOST)
	cmd.cruise = phase == "flight"
	cmd.launch_time = mission_time
	cmd.shield_regen = hurt <= 0.0
	flight.step(pilot, cmd, dt)
	aim = -pilot.basis.z
	exterior.rotation.z = flight.bank
	check_collisions()

func check_collisions() -> void:
	var pos := pilot.position
	var deck := DECK.grow(2.2)
	if deck.has_point(pos):
		var closest := INF
		var normal := Vector3.ZERO
		for axis in 3:
			for signum in [-1, 1]:
				var dist := absf(pos[axis] - (deck.position[axis] if signum < 0 else deck.end[axis]))
				if dist < closest:
					closest = dist
					normal = Vector3.ZERO
					normal[axis] = signum
		bounce(normal, closest)
	for rock in obstacles:
		var radius: float = rock.radius + 2.5
		var offset: Vector3 = pilot.position - rock.pos
		if offset.length_squared() < radius * radius:
			bounce(offset.normalized(), radius - offset.length())
	if pilot.position.length_squared() > 5400.0 * 5400.0:
		if mission_time >= location_warning:
			announce("Leaving the carrier’s signal range. Return to Angelus.", 2.8)
			location_warning = mission_time + 6.0
		var radial := pilot.position.normalized()
		flight.velocity -= radial * maxf(0.0, flight.velocity.dot(radial) + 16.0)
		pilot.position = pilot.position.limit_length(5470.0)

func bounce(normal: Vector3, depth: float) -> void:
	pilot.position += normal * (depth + 0.05)
	var closing := -flight.velocity.dot(normal)
	if closing > 0.0:
		flight.velocity += normal * closing * 1.3
		if closing > 18.0: damage(minf(0.38, closing * 0.003))

func mission(dt: float) -> void:
	if phase == "flight":
		navigate(dt)
	if shard:
		shard_time += dt
		shard.position = shard.position.lerp(pilot.position, 1.0 - exp(-dt * (1.3 + shard_time * 1.9)))
		if shard_time >= 2.3 or shard.position.distance_to(pilot.position) < 4.0:
			shard.queue_free()
			shard = null
			evolved = true
			evolved_gained.emit()
			flight.shield = 1.0
			hull = minf(1.0, hull + 0.34)
			shake = 0.18
			cue(ScoreCatalog.Cue.EVOLVE)
			announce("Symbiosis complete. Twin pulse online.", 3.5)
	if next_wave >= 0.0:
		next_wave -= dt
		if next_wave <= 0.0:
			next_wave = -1.0
			spawn_wave(wave + 1)

func navigate(dt: float) -> void:
	if gate_timer >= 0.0:
		var before := gate_timer
		gate_timer -= dt
		if int(gate_timer * 1.6) != int(before * 1.6):
			fx.burst(BEACONS[2].pos, 34.0, Effects.SOLAR, true)
		if gate_timer <= 0.0:
			gate_timer = -1.0
			beacon.visible = false
			if spawn_wave(1):
				change_phase(ScoreCatalog.Phase.COMBAT)
				announce("Contacts emerging. Kestrels, break formation.", 3.3)
		return
	if leg >= BEACONS.size():
		return
	if not briefed and mission_time >= 4.0:
		briefed = true
		announce("Beacon marked ahead. Fly in and ease off to scan.", 3.8)
	var spot: Vector3 = BEACONS[leg].pos
	var dist := pilot.position.distance_to(spot)
	var inside := dist < SCAN_RADIUS
	leg_time += dt
	scan = scan + dt / SCAN_TIME if inside else maxf(0.0, scan - dt * 0.12)
	guide = not inside and (dist > leg_start + ASTRAY or leg_time > GUIDE_AFTER)
	if guide and mission_time >= guide_note:
		guide_note = mission_time + 9.0
		stats.guided += 1
		announce("Off course. Follow the Kestrels to the beacon.", 3.2)
	if scan >= 1.0 or leg_time >= LEG_TIMEOUT:
		complete_leg(scan < 1.0)

func complete_leg(automatic: bool) -> void:
	var name: String = BEACONS[leg].name
	if automatic:
		stats.auto_scans += 1
	leg += 1
	leg_time = 0.0
	scan = 0.0
	guide = false
	cue_at(ScoreCatalog.Cue.UI, beacon.position)
	if leg < BEACONS.size():
		var text := "%s charted. %s." % [name, BEACONS[leg].brief]
		announce(("Angelus completed the scan. " if automatic else "") + text, 3.6)
		leg_start = pilot.position.distance_to(BEACONS[leg].pos)
		place_beacon()
	else:
		announce("The Veil is tearing open.", 3.4)
		gate_timer = 3.8
		beacon_beam.visible = false
		fx.burst(BEACONS[2].pos, 34.0, Effects.SOLAR, true)
		cue(ScoreCatalog.Cue.BOSS)

func pulse_beacon() -> void:
	if not beacon.visible:
		return
	# The solid core would swallow the camera once the gate swells, so only the ring stays.
	beacon_ring.get_child(1).visible = leg < BEACONS.size()
	var k := 1.0 + 0.06 * sin(clock * 3.0)
	if guide:
		k = 1.0 + 0.3 * absf(sin(clock * 5.0))
	elif leg >= BEACONS.size():
		k = 2.1 + 0.25 * sin(clock * 9.0)
	k *= 1.0 - 0.3 * clampf(scan, 0.0, 1.0)
	beacon_ring.scale = Vector3.ONE * k

func bearing_text(spot: Vector3) -> String:
	var rel: Vector3 = pilot.basis.inverse() * (spot - pilot.position)
	var dist := rel.length()
	var yaw := rad_to_deg(atan2(rel.x, -rel.z))
	var pitch := rad_to_deg(asin(clampf(rel.y / maxf(dist, 0.01), -1.0, 1.0)))
	var range_text := "%d m" % roundi(dist) if dist < 1000.0 else "%.1f km" % (dist / 1000.0)
	var parts := []
	if absf(yaw) > 120.0:
		parts.append("turn around")
	elif absf(yaw) > 7.0:
		parts.append("%d° %s" % [roundi(absf(yaw)), "right" if yaw > 0.0 else "left"])
	if absf(pitch) > 7.0 and absf(yaw) <= 120.0:
		parts.append("%d° %s" % [roundi(absf(pitch)), "up" if pitch > 0.0 else "down"])
	if parts.is_empty():
		parts.append("dead ahead")
	return range_text + "  " + ", ".join(parts)

# Returns false, and returns to the title, if the factory rejects a ship of the wave. The whole
# wave is built before the wave number, phase or message change.
func spawn_wave(number: int) -> bool:
	var boss := number == 3
	var count := 1 if boss else 3
	var ships := new_ships(Models.ShipKind.BOSS if boss else Models.ShipKind.ENEMY, count)
	if ships.is_empty():
		push_error("main.gd: wave %d could not be built; returning to the title" % number)
		enter_menu()
		return false
	wave = number
	if boss:
		change_phase(ScoreCatalog.Phase.BOSS)
		cue(ScoreCatalog.Cue.BOSS)
		announce("The brood heart emerges. Its armor is sealed. Read its tells.", 3.8)
	for i in count:
		var node := ships[i]
		add_child(node)
		var local := Vector3((i - 1) * 47.0, [8.0, -4.0, 16.0][i], -178.0 - i * 23.0)
		if boss: local = Vector3(0, 12, -258)
		node.position = pilot.to_global(local)
		node.look_at(pilot.position, pilot.basis.y)
		var hp := BOSS_HP if boss else (30.0 if wave == 1 else 44.0)
		var enemy := {"node":node, "boss":boss, "hp":hp, "max_hp":hp, "vel":Vector3.ZERO, "age":0.0,
			"timer":2.4 + i * 0.9, "index":i, "anchor":pilot.basis, "salvo":0, "radius":17.5 if boss else 4.6,
			"state":"idle", "aim_t":0.0, "point":Vector3.ZERO, "burst":0, "burst_t":0.0, "react":1.5, "slide":Vector3.ZERO,
			"line":null, "exposed":false, "mode":"enter", "mode_t":4.5, "stage":0, "step":0, "attack":"", "calm":0.0,
			"dying":0.0, "tick":0.0}
		if boss:
			var halo := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.95
			torus.outer_radius = 1.0
			torus.rings = 48
			torus.ring_segments = 4
			halo.mesh = torus
			halo.material_override = glow_material(Effects.BLOOM)
			halo.rotation.x = PI * 0.5
			halo.scale = Vector3.ONE * 23.0
			halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			halo.visible = false
			node.add_child(halo)
			enemy.halo = halo
		enemies.append(enemy)
		fx.burst(node.position, 13.0 if boss else 4.5, Effects.SOLAR, true)
	target = nearest_target()
	return true

func update_squad(dt: float) -> void:
	ally_delay -= dt
	var steer_to := Vector3.ZERO
	if guide and leg < BEACONS.size():
		steer_to = pilot.position.direction_to(BEACONS[leg].pos)
	for i in wing.size():
		var node: Node3D = wing[i]
		var side := 1.0 if i else -1.0
		var local := Vector3(side * (20.0 + 3.0 * sin(clock * 0.5)), 4.0 + 2.7 * cos(clock * 0.8 + i), -28 - 6 * i)
		if phase != "flight":
			local = Vector3(side * (40 + 20 * sin(0.58*clock)), 11.0 * sin(clock + i * 3.2), -48.0 + 39.0 * cos(0.48 * clock + i))
		var goal := pilot.to_global(local)
		if steer_to != Vector3.ZERO:
			goal = pilot.position + steer_to * 85.0 + pilot.basis.x * side * 18.0 + Vector3.UP * (3.0 * i)
		node.position = node.position.lerp(goal, 1.0 - exp(-dt * 2.8))
		var facing := pilot.basis
		if steer_to != Vector3.ZERO:
			facing = look_basis(steer_to)
		if not enemies.is_empty():
			var foe: Node3D = enemies[i % enemies.size()].node
			var direction := node.position.direction_to(foe.position)
			facing = look_basis(direction)
			if ally_delay <= 0.0:
				add_bolt(node.position, direction, false, 1.0)
		node.basis = node.basis.orthonormalized().slerp(facing, 1.0 - exp(-dt * 3.4)).scaled(Vector3.ONE * 0.79)
	if ally_delay <= 0.0: ally_delay = 1.25

func look_basis(direction: Vector3) -> Basis:
	if direction.is_zero_approx(): return Basis.IDENTITY
	return Basis.looking_at(direction, Vector3.UP if absf(direction.y) < 0.98 else Vector3.RIGHT)

func lead_point(origin: Vector3, speed: float) -> Vector3:
	var travel := minf(1.3, origin.distance_to(pilot.position) / speed)
	return pilot.position + flight.velocity * travel * 0.75

func set_line(foe: Dictionary, from: Vector3, dir: Vector3, length: float, frozen: bool) -> void:
	var node: MeshInstance3D = foe.line
	if node == null:
		node = MeshInstance3D.new()
		node.mesh = line_mesh
		node.material_override = glow_material(Effects.SOLAR, 0.4)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		foe.line = node
	node.visible = true
	node.basis = look_basis(dir)
	var width := 0.5 if frozen else 0.16
	node.scale = Vector3(width, width, length)
	node.position = from + dir * length * 0.5
	var mat: StandardMaterial3D = node.material_override
	mat.albedo_color = Color(2.4, 0.2, 0.12, 0.85) if frozen else Color(2.0, 0.9, 0.3, 0.4)

func hide_line(foe: Dictionary) -> void:
	if foe.line:
		foe.line.visible = false

func clear_hostile_bolts() -> void:
	# Expire rather than remove: this can run while move_bolts is walking the array.
	for bolt in bolts:
		if bolt.hostile:
			bolt.life = 0.0
			bolt.node.visible = false

func update_enemies(dt: float) -> void:
	for foe in enemies.duplicate():
		var node: Node3D = foe.node
		foe.age += dt
		if foe.mode == "dying":
			dying(foe, dt)
			continue
		var t: float = foe.age
		var boss: bool = foe.boss
		var offset: Vector3
		var j: int = foe.index
		if boss:
			foe.calm = move_toward(foe.calm, 1.0 if foe.exposed else 0.0, dt * 0.9)
			var c: float = foe.calm
			offset = Vector3(lerpf(46.0, 16.0, c) * sin(t * 0.34), lerpf(24.0, 8.0, c) * sin(t * 0.74),
				lerpf(-155.0 + 23.0 * sin(t * 0.43), -124.0, c))
		else:
			var a := t * 0.49 + j * 2.09
			offset = Vector3(58 * sin(a) + (j - 1) * 19, 26 * cos(a * 1.37), -113.0 - 31 * sin(a * 1.32))
		var dest: Vector3 = pilot.position + foe.anchor * offset
		# Let the pilot overtake a formation. Only match speed when recovering
		# from a distant pass, so small course changes visibly close the gap.
		var separation := node.position.distance_to(pilot.position)
		var chase := smoothstep(240.0, 480.0, separation)
		var speed_limit := lerpf(34.0 if boss else 68.0, 265.0, chase)
		var tracking := lerpf(0.04 if boss else 0.17, 0.92, chase)
		var wanted := ((dest - node.position) * 0.72 + flight.velocity * tracking).limit_length(speed_limit)
		if not boss:
			# Fighters break away when the player's guns settle on them.
			foe.react -= dt
			if foe.react <= 0.0 and separation < 320.0 and aim.angle_to(node.position - pilot.position) < 0.06:
				foe.react = rng.randf_range(1.6, 2.4)
				if rng.randf() < 0.65:
					var sideways: Vector3 = pilot.basis.x * (1.0 if rng.randf() < 0.5 else -1.0) + pilot.basis.y * rng.randf_range(-0.6, 0.6)
					foe.slide = sideways.normalized() * 78.0
			foe.slide = foe.slide.move_toward(Vector3.ZERO, dt * 150.0)
			wanted += foe.slide
		foe.vel = foe.vel.lerp(wanted, 1.0 - exp(-dt * 3.0))
		node.position += foe.vel * dt
		var toward := pilot.position - node.position
		if toward.length() < foe.radius + 3.0:
			bounce(toward.normalized(), foe.radius + 3.0 - toward.length())
			if hurt <= 0.0: damage(0.24)
		node.basis = node.basis.slerp(look_basis(toward.normalized()), 1.0 - exp(-dt * 4.2))
		if boss:
			boss_brain(foe, dt)
		else:
			fighter_brain(foe, dt)

# A fighter telegraphs with a tracking line, freezes it, then fires along that line.
# Anything that changes course after the freeze slips through.
func fighter_brain(foe: Dictionary, dt: float) -> void:
	var node: Node3D = foe.node
	if foe.burst > 0:
		foe.burst_t -= dt
		if foe.burst_t <= 0.0:
			foe.burst -= 1
			foe.burst_t = 0.24
			fighter_shot(foe)
		return
	foe.timer -= dt
	if foe.state == "idle":
		hide_line(foe)
		if foe.timer <= 0.0:
			foe.state = "aim"
			foe.aim_t = 0.95 if wave == 1 else 0.8
			stats.telegraphs += 1
	else:
		foe.aim_t -= dt
		if foe.aim_t > 0.34:
			foe.point = lead_point(node.position, 112.0)
		var length := minf(node.position.distance_to(pilot.position) + 20.0, 240.0)
		set_line(foe, node.position, node.position.direction_to(foe.point), length, foe.aim_t <= 0.34)
		if foe.aim_t <= 0.0:
			foe.state = "idle"
			foe.timer = rng.randf_range(2.1, 3.1)
			hide_line(foe)
			foe.burst = 2 if (wave == 2 and foe.index == 0) else 1
			foe.burst_t = 0.0

func fighter_shot(foe: Dictionary) -> void:
	stats.fired += 1
	var node: Node3D = foe.node
	var dir: Vector3 = node.position.direction_to(foe.point)
	if wave == 2 and foe.index == 1:
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT).normalized()
		for i in range(-1, 2):
			add_bolt(node.position, (dir + side * 0.055 * i).normalized(), true, 0.12, 112.0)
	else:
		add_bolt(node.position, dir, true, 0.15, 112.0)
	cue_at(ScoreCatalog.Cue.ENEMY_SHOT, node.position)

func attack_time(kind: String, stage: int) -> float:
	return {"lance":[1.35, 1.2, 1.05], "curtain":[1.6, 1.5, 1.4], "fan":[1.2, 1.1, 1.0]}[kind][stage]

func attack_speed(kind: String, stage: int) -> float:
	return {"lance":150.0, "curtain":[85.0, 92.0, 100.0][stage], "fan":125.0}[kind]

func attack_label(kind: String) -> String:
	return {"lance":"Lance charging. Break aside!", "curtain":"Spore curtain. Slip through the gap!", "fan":"Shard fan. Strafe clear!"}[kind]

func boss_brain(foe: Dictionary, dt: float) -> void:
	var node: Node3D = foe.node
	foe.mode_t -= dt
	var halo: MeshInstance3D = foe.halo
	halo.visible = foe.exposed
	if foe.exposed:
		halo.scale = Vector3.ONE * (23.0 + 2.0 * sin(clock * 8.0))
	if foe.burst > 0:
		foe.burst_t -= dt
		if foe.burst_t <= 0.0:
			foe.burst -= 1
			foe.burst_t = 0.24
			add_bolt(node.position, node.position.direction_to(foe.point), true, 0.24, 150.0, 1.7)
			cue_at(ScoreCatalog.Cue.ENEMY_SHOT, node.position)
	match foe.mode:
		"enter":
			if foe.mode_t <= 0.0:
				foe.mode = "recover"
				foe.mode_t = 1.0
		"recover":
			hide_line(foe)
			if foe.mode_t <= 0.0:
				var cycle: Array = BOSS_CYCLES[foe.stage]
				if foe.step >= cycle.size():
					open_core(foe)
				else:
					var kind: String = cycle[foe.step]
					foe.attack = kind
					foe.mode = "tele"
					foe.mode_t = attack_time(kind, foe.stage)
					foe.point = lead_point(node.position, attack_speed(kind, foe.stage))
					stats.telegraphs += 1
					announce(attack_label(kind), foe.mode_t + 0.6)
		"tele":
			var kind: String = foe.attack
			if foe.mode_t > 0.4:
				foe.point = lead_point(node.position, attack_speed(kind, foe.stage))
			set_line(foe, node.position, node.position.direction_to(foe.point), minf(node.position.distance_to(pilot.position) + 30.0, 300.0), foe.mode_t <= 0.4)
			if foe.mode_t <= 0.0:
				fire_boss(foe)
		"exposed":
			if foe.mode_t <= 0.0:
				close_core(foe)
		"stagger":
			if foe.mode_t <= 0.0:
				foe.mode = "recover"
				foe.mode_t = 1.2
				foe.step = 0

func fire_boss(foe: Dictionary) -> void:
	var node: Node3D = foe.node
	var kind: String = foe.attack
	var stage: int = foe.stage
	var dir: Vector3 = node.position.direction_to(foe.point)
	var speed := attack_speed(kind, stage)
	match kind:
		"lance":
			add_bolt(node.position, dir, true, 0.24, speed, 1.7)
			foe.burst = 2
			foe.burst_t = 0.24
		"curtain":
			var point: Vector3 = node.position + dir * node.position.distance_to(pilot.position)
			var right: Vector3 = pilot.basis.x
			right = (right - dir * right.dot(dir)).normalized()
			var width := 3 if stage == 0 else 2
			var gap := rng.randi_range(0, 9 - width)
			for i in 9:
				if i >= gap and i < gap + width:
					continue
				var spot := point + right * (i - 4) * 14.0
				add_bolt(node.position, node.position.direction_to(spot), true, 0.13, speed, 1.15)
		"fan":
			var side := dir.cross(Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT).normalized()
			for i in range(-2, 3):
				add_bolt(node.position, (dir + side * 0.05 * i).normalized(), true, 0.12, speed)
	cue_at(ScoreCatalog.Cue.ENEMY_SHOT, node.position)
	hide_line(foe)
	foe.step += 1
	foe.mode = "recover"
	foe.mode_t = {"lance":1.1, "curtain":1.4, "fan":1.0}[kind]

func open_core(foe: Dictionary) -> void:
	foe.exposed = true
	foe.mode = "exposed"
	foe.mode_t = EXPOSURE[foe.stage]
	stats.exposures += 1
	fx.burst(foe.node.position, 12.0, Effects.BLOOM, true)
	cue_at(ScoreCatalog.Cue.BOSS, foe.node.position)
	announce("Armor venting. The core is open. Fire!", 3.0)
	core_opened.emit(foe)

func close_core(foe: Dictionary) -> void:
	foe.exposed = false
	foe.mode = "recover"
	foe.mode_t = 1.4
	foe.step = 0
	announce("Armor resealing. Brace for its next attack.", 2.6)
	core_closed.emit(foe)

func hit_boss(foe: Dictionary, amount: float, pos: Vector3) -> void:
	if foe.mode == "dying":
		return
	var floor_hp: float = BOSS_FLOORS[foe.stage]
	if not foe.exposed:
		foe.hp = maxf(floor_hp + 1.0, foe.hp - amount * 0.04)
		stats.deflected += 1
		fx.burst(pos, 0.75, Effects.ICE)
		return
	foe.hp -= amount
	fx.burst(pos, 1.7, Effects.BLOOM)
	cue_at(ScoreCatalog.Cue.HIT, pos)
	if foe.hp > floor_hp:
		return
	foe.hp = floor_hp
	foe.exposed = false
	core_closed.emit(foe)
	clear_hostile_bolts()
	hide_line(foe)
	fx.burst(foe.node.position, 26.0, Effects.SOLAR, true)
	if foe.stage >= BOSS_FLOORS.size() - 1:
		foe.mode = "dying"
		foe.dying = 4.6
		foe.tick = 0.0
		foe.halo.visible = false
		ending = foe.dying
		locked = false
		target = {}
		cue_at(ScoreCatalog.Cue.KILL, foe.node.position)
		announce("The brood heart is collapsing!", 4.0)
		return
	foe.stage += 1
	foe.mode = "stagger"
	foe.mode_t = 3.2
	foe.step = 0
	stats.ruptures += 1
	shake = 0.3
	cue_at(ScoreCatalog.Cue.KILL, foe.node.position)
	announce("Armor plate shattered! The heart is enraged.", 3.2)

func dying(foe: Dictionary, dt: float) -> void:
	var node: Node3D = foe.node
	foe.dying -= dt
	foe.tick -= dt
	ending = maxf(0.0, foe.dying)
	node.position += foe.vel * dt
	foe.vel = foe.vel.lerp(Vector3.ZERO, 1.0 - exp(-dt * 1.4))
	if foe.tick <= 0.0:
		foe.tick = 0.3
		var burst_pos: Vector3 = node.position + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 9.0
		fx.burst(burst_pos, 9.0, Effects.SOLAR, true)
		shake = maxf(shake, 0.2)
		cue_at(ScoreCatalog.Cue.KILL, burst_pos)
	if foe.dying <= 0.0:
		fx.burst(node.position, 40.0, Effects.SOLAR, true)
		ending = 0.0
		cue_at(ScoreCatalog.Cue.KILL, node.position)
		if foe.line:
			foe.line.queue_free()
		node.queue_free()
		enemies.erase(foe)
		finish(true)

func nearest_target(anywhere := false) -> Dictionary:
	var best := {}
	var best_score := -INF
	for foe in enemies:
		if foe.mode == "dying":
			continue
		var diff: Vector3 = foe.node.position - pilot.position
		var dot := aim.dot(diff.normalized())
		var rank := dot - diff.length() * 0.000075
		if rank > best_score and (anywhere or dot > 0.0):
			best_score = rank
			best = foe
	return best

func intercept(foe: Dictionary) -> Vector3:
	var diff: Vector3 = foe.node.position - pilot.position
	var v: Vector3 = foe.vel
	var a := SHOT_SPEED * SHOT_SPEED - v.length_squared()
	var b := diff.dot(v)
	var travel := (b + sqrt(maxf(0.0, b * b + a * diff.length_squared()))) / maxf(1.0, a)
	return foe.node.position + v * minf(travel, 2.0)

func shoot() -> void:
	fire_delay = (0.105 if evolved else 0.13) * flight.tuning.fire_interval_scale[flight.power]
	var destination := pilot.position + aim * 180.0
	if not target.is_empty():
		var lead := intercept(target)
		var tolerance := 0.1 if target.boss else 0.085
		if aim.angle_to(pilot.position.direction_to(lead)) <= tolerance:
			destination = lead
	barrel *= -1
	for side in ([-1, 1] if evolved else [barrel]):
		var origin := pilot.to_global(Vector3(2.35 * side, -0.32, -2.2))
		add_bolt(origin, origin.direction_to(destination), false, 3.8 if evolved else 4.0)
	cue(ScoreCatalog.Cue.SHOT)

func add_bolt(pos: Vector3, dir: Vector3, hostile: bool, amount: float, speed := SHOT_SPEED, size := 1.0) -> void:
	var node := fx.bolt(pos, dir, hostile, evolved)
	node.scale *= size
	bolts.append({"node":node, "v":dir * speed, "hostile":hostile, "damage":amount, "life":4.0 if hostile else 1.8})

func move_bolts(dt: float) -> void:
	for i in range(bolts.size() - 1, -1, -1):
		var bolt: Dictionary = bolts[i]
		var node: Node3D = bolt.node
		var start := node.position
		node.position += bolt.v * dt
		bolt.life -= dt
		if bolt.hostile:
			if bolt.life <= 0.0:
				node.queue_free()
				bolts.remove_at(i)
				continue
			var nearest := Geometry3D.get_closest_point_to_segment(pilot.position, start, node.position)
			if nearest.distance_squared_to(pilot.position) < 11.56:
				damage(bolt.damage)
				bolt.life = 0.0
		else:
			for foe in enemies:
				var pos: Vector3 = foe.node.position
				var closest := Geometry3D.get_closest_point_to_segment(pos, start, node.position)
				if closest.distance_squared_to(pos) <= foe.radius * foe.radius:
					hit(foe, bolt.damage, closest)
					bolt.life = 0.0
					break
		if bolt.life <= 0.0:
			node.queue_free()
			bolts.remove_at(i)
		if not flying(): return

func hit(foe: Dictionary, amount: float, pos: Vector3) -> void:
	if foe.boss:
		hit_boss(foe, amount, pos)
		return
	foe.hp -= amount
	fx.burst(pos, 1.45, Effects.ICE)
	if foe.hp > 0.0:
		cue_at(ScoreCatalog.Cue.HIT, pos)
		return
	var origin: Vector3 = foe.node.position
	fx.burst(origin, 6.0, Effects.SOLAR, true)
	cue_at(ScoreCatalog.Cue.KILL, origin)
	if target == foe:
		target = {}
		locked = false
	hide_line(foe)
	if foe.line:
		foe.line.queue_free()
	foe.node.queue_free()
	enemies.erase(foe)
	kills += 1
	if kills == 1:
		shard = fx.particle(Effects.BLOOM, origin)
		shard.scale = Vector3.ONE * 1.7
		shard_time = 0.0
		announce("Unknown signal linked to your hull.", 2.0)
	if enemies.is_empty():
		if wave == 2:
			next_wave = 7.0
			hull = minf(1.0, hull + 0.25)
			announce("Something is pulling the wreckage together.", 3.8)
		else:
			next_wave = 3.0
			hull = minf(1.0, hull + 0.1)

func damage(amount: float) -> void:
	if not flying() or ending > 0.0: return
	if flight.dodge > 0.0:
		stats.dodged += 1
		return
	stats.hits += 1
	hurt = 3.4
	shake = 0.58
	cue(ScoreCatalog.Cue.DAMAGE)
	amount *= flight.tuning.damage_taken_scale[flight.power]
	var absorbed := minf(flight.shield, amount)
	flight.shield -= absorbed
	hull = maxf(0.0, hull - (amount - absorbed))
	if hull <= 0.0: finish(false)

func finish(won: bool) -> void:
	locked = false
	message_time = 0.0
	if not won:
		cue(ScoreCatalog.Cue.KILL)
		exterior.visible = false
		cockpit_view.visible = false
		fx.burst(pilot.position, 4.5, Effects.SOLAR, true)
	change_phase(ScoreCatalog.Phase.VICTORY if won else ScoreCatalog.Phase.DEFEAT)

func update_camera(dt: float) -> void:
	speed_blur.visible = controls.settings.blur and flight.boosting and flying()
	if phase == "menu":
		var angle := 0.42 + 0.13 * sin(clock * 0.17)
		pilot.position = Vector3(4.4, 0.18 + sin(clock * 0.57) * 0.15, -0.5)
		pilot.rotation = Vector3(0.085, angle, -0.115 + 0.04 * sin(clock * 0.29))
		camera.transform = Transform3D(Basis(Vector3.RIGHT, -0.11), Vector3(0, 3.0, 10.6))
		return
	var offset := Vector3(0, 1.0, -1.2) if cockpit else Vector3(0.0, 3.47, 14.4)
	var pitch := 0.0 if cockpit else -0.047
	var blur: bool = controls.settings.blur and flight.boosting and flying()
	var desired_fov := 66.0 if cockpit else 61.0
	if blur: desired_fov += 8.0
	camera.fov = lerpf(camera.fov, desired_fov, 1.0 - exp(-dt * 5.5))
	var shake_factor := shake if controls.settings.shake else 0.0
	offset += Vector3(sin(clock * 85.0),cos(clock * 68.0),0) * shake_factor * (0.08 if cockpit else 0.26)
	var roll := flight.bank * (0.22 if cockpit else 0.085)
	camera.transform = pilot.transform * Transform3D(Basis.from_euler(Vector3(pitch,0,roll)),offset)

func screen_point(world_pos: Vector3) -> Vector2:
	if not camera.is_position_behind(world_pos):
		return camera.unproject_position(world_pos)
	return Vector2(-1,-1)

func hud_data() -> Dictionary:
	var size := get_viewport().get_visible_rect().size
	var center := size * 0.5
	var bounds := center - Vector2(52.0, 72.0)
	var targets := []
	var boss_hp := 0.0
	for foe in enemies:
		var pos: Vector3 = foe.node.position
		var onscreen := not camera.is_position_behind(pos)
		var local := camera.to_local(pos)
		var p := camera.unproject_position(pos) if onscreen else center + Vector2(local.x, -local.y) * 10000.0
		var delta := p - center
		if not onscreen or absf(delta.x) > bounds.x or absf(delta.y) > bounds.y:
			onscreen = false
			if delta.is_zero_approx(): delta = Vector2(1,0)
			p = center + delta / maxf(absf(delta.x) / bounds.x, absf(delta.y) / bounds.y)
		var hp: float = foe.hp / foe.max_hp
		if foe.boss: boss_hp = hp
		targets.append({"pos":p,"distance":pos.distance_to(pilot.position),"hp":hp,
			"boss":foe.boss,"selected":foe == target,"on_screen":onscreen})
	var lead := Vector2(-1,-1) if target.is_empty() else screen_point(intercept(target))
	var boss_exposed := false
	var warning := ""
	var objective := "Fly with your squadron"
	var waypoint := {}
	var progress := 1.0
	if phase == "flight":
		if gate_timer >= 0.0:
			objective = "The Veil is opening"
		elif leg < BEACONS.size():
			var spot: Vector3 = BEACONS[leg].pos
			var dist := pilot.position.distance_to(spot)
			if dist < SCAN_RADIUS:
				objective = "Scanning %s  %d%%" % [BEACONS[leg].name, roundi(clampf(scan, 0.0, 1.0) * 100.0)]
			else:
				objective = BEACONS[leg].brief + "  " + bearing_text(spot)
				if guide: objective = "Follow Kestrels  " + bearing_text(spot)
			progress = (leg + clampf(1.0 - dist / leg_start, 0.0, 1.0) * 0.7 + clampf(scan, 0.0, 1.0) * 0.3) / BEACONS.size()
			var local := camera.to_local(spot)
			var onscreen := not camera.is_position_behind(spot)
			var p := camera.unproject_position(spot) if onscreen else center + Vector2(local.x, -local.y) * 10000.0
			var offset := p - center
			if not onscreen or absf(offset.x) > bounds.x or absf(offset.y) > bounds.y:
				onscreen = false
				if offset.is_zero_approx(): offset = Vector2(1, 0)
				p = center + offset / maxf(absf(offset.x) / bounds.x, absf(offset.y) / bounds.y)
			waypoint = {"pos":p, "distance":dist, "on_screen":onscreen, "name":BEACONS[leg].name, "scan":scan}
		progress = clampf(progress, 0.0, 1.0)
	elif phase == "combat":
		objective = "Break the swarm. Dodge the lines"
		for foe in enemies:
			if foe.state == "aim":
				warning = "Shot line locked. Break!" if foe.aim_t <= 0.34 else "Hostile aiming"
	elif phase == "boss":
		objective = "Destroy the brood heart"
		for foe in enemies:
			if not foe.boss:
				continue
			boss_exposed = foe.exposed
			var stage_text := "%d/3" % (foe.stage + 1)
			match foe.mode:
				"enter": objective = "Brood heart closing in"
				"recover","tele": objective = "Plate %s sealed. Dodge" % stage_text
				"exposed": objective = "CORE OPEN %s. FIRE! %ds" % [stage_text, ceili(foe.mode_t)]
				"stagger": objective = "Plate shattered. Brace"
				"dying": objective = "Brood heart collapsing"
			if foe.mode == "tele":
				warning = attack_label(foe.attack) if foe.mode_t > 0.4 else "FIRING. Move now!"
	return {"mode":mode, "phase":phase, "time":clock, "mission_time":mission_time,
		"hull":hull, "shield":flight.shield, "energy":flight.energy, "boss_hp":boss_hp, "speed":flight.velocity.length(),
		"power":Power.label(flight.power), "drift":flight.drift, "cockpit":cockpit, "evolved":evolved, "boosting":flight.boosting,
		"objective":objective, "message_time":message_time, "kills":kills, "total":MISSION_SIZE,
		"reticle":screen_point(pilot.position + aim * 175.0), "lead":lead, "targets":targets, "locked":locked,
		"menu_items":menu_items(), "selected":selected, "rebinding":controls.is_capturing(), "mapping":mapping,
		"shake":controls.settings.shake, "blur":controls.settings.blur, "flashes":controls.settings.flashes,
		"progress":progress, "pad":nav.device == "pad", "pad_note":pad_note if pad_note_t > 0.0 else "",
		"pad_keys":pad_keys(), "hints":Hints.labels(controls), "damage":clampf(shake * 1.5,0.0,1.0),
		"boss_exposed":boss_exposed, "warning":warning, "waypoint":waypoint, "guide":guide}
