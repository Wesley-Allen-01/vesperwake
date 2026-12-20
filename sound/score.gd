extends Node
## Adaptive score and positional sound effects, streamed from the baked bank.

const Catalog = preload("res://sound/score_catalog.gd")
const FADE_FLOOR_DB := -60.0
const POOL_SIZE := 28
const IMMEDIATE_CUT_WINDOW := 0.02

class Stem:
	var player: AudioStreamPlayer
	var active := false
	var gain := FADE_FLOOR_DB
	var target := FADE_FLOOR_DB
	var rate := 0.0

var requested_phase := Catalog.Phase.UNSET
var playing_phase := Catalog.Phase.UNSET
var _bus_music := "Music"
var _bus_sfx := "SFX"
var _music_base_db := 0.0
var _duck := 0.0

var _catalog := Catalog.new()
var _stems: Dictionary[Catalog.StemId, Stem] = {}
enum Bank { LOADING, READY, FAILED }
var _bank := Bank.LOADING
var _load_failures := {}
var _queued := Catalog.Phase.UNSET
var _queue_t := 0.0
var _stinger_fade: Tween

var _streams: Dictionary[String, AudioStream] = {}
var _loading: Array[String] = []
var _pool: Array = []
var _pool_t := PackedFloat64Array()
var _ui_player: AudioStreamPlayer
var _sting_player: AudioStreamPlayer
var _last := {}
var _down := false
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_setup_buses()
	if not _catalog.error.is_empty():
		_load_failures[Catalog.MANIFEST_PATH] = _catalog.error
		_settle_bank()
		return
	for file in _catalog.paths:
		_request(file)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.bus = _bus_sfx
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.max_distance = 3000.0
		p.max_db = 0.0
		p.attenuation_filter_cutoff_hz = 9000.0
		p.panning_strength = 1.2
		add_child(p)
		_pool.append(p)
	_pool_t.resize(POOL_SIZE); _pool_t.fill(0.0)
	_ui_player = AudioStreamPlayer.new(); _ui_player.bus = _bus_sfx; add_child(_ui_player)
	_sting_player = AudioStreamPlayer.new(); _sting_player.bus = _bus_music; add_child(_sting_player)

func _exit_tree() -> void:
	shutdown()

func shutdown() -> void:
	if _down:
		return
	_down = true
	if _stinger_fade:
		_stinger_fade.kill()
	# Release every stream so quitting leaves no playbacks or resources alive.
	for c in get_children():
		if c is AudioStreamPlayer or c is AudioStreamPlayer3D:
			c.stop()
			c.stream = null
			remove_child(c)
			c.free()
	_stems.clear()
	_pool.clear()
	_streams.clear()
	_loading.clear()
	_queued = Catalog.Phase.UNSET
	requested_phase = Catalog.Phase.UNSET
	playing_phase = Catalog.Phase.UNSET
	var bus := AudioServer.get_bus_index(_bus_music)
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, _music_base_db)
# ---------------------------------------------------------------- public API
func is_ready() -> bool:
	return _bank == Bank.READY and not _down

## True once loading has settled with at least one required asset missing or unusable.
func has_failed() -> bool:
	return _bank == Bank.FAILED

## Stream id -> reason, for every required asset that could not be used.
func load_failures() -> Dictionary:
	return _load_failures

func loaded_count() -> int:
	return _streams.size()

func bank_files() -> PackedStringArray:
	return _catalog.paths.duplicate()

func stem_ids() -> Array[Catalog.StemId]:
	return _catalog.stems.keys()

func beat_seconds() -> float:
	return _catalog.beat_seconds

## Playback telemetry, with no mutable player exposed.
func stem_state(id: Catalog.StemId) -> Dictionary:
	if not _stems.has(id):
		return {}
	var player := _stems[id].player
	return {
		"active": _stems[id].active, "playing": player.playing, "gain_db": player.volume_db,
		"position": player.get_playback_position(), "length": player.stream.get_length(),
		"loop": player.stream.loop,
	}

func set_phase(phase: Catalog.Phase) -> void:
	if _down or _bank == Bank.FAILED:
		return
	if phase == Catalog.Phase.UNSET or not _catalog.phases.has(phase):
		push_warning("score.gd: no music for phase %s" % phase)
		return
	if phase == requested_phase:
		return
	requested_phase = phase
	if is_ready():
		_schedule_phase(phase)

func _schedule_phase(phase: Catalog.Phase) -> void:
	_queued = Catalog.Phase.UNSET
	if _catalog.phases[phase].cut == Catalog.Cut.NEXT_BEAT:
		var wait := _time_to_beat()
		if wait > IMMEDIATE_CUT_WINDOW:
			_queued = phase
			_queue_t = wait
			return
	_apply(phase)

func play_fx(kind: Catalog.Cue, at: Vector3) -> void:
	if _down:
		return
	if not _catalog.cues.has(kind):
		push_warning("score.gd: unknown cue %s" % kind)
		return
	var spec := _catalog.cues[kind]
	if _bank == Bank.FAILED or spec.files.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _last.has(kind) and now - float(_last[kind]) < spec.cooldown:
		return
	var names := spec.files
	var key := names[_rng.randi() % names.size()]
	if not _streams.has(key):
		return
	_last[kind] = now
	var pitch := 1.0 + _rng.randf_range(-spec.pitch_jitter, spec.pitch_jitter)
	if spec.duck != null:
		_duck = minf(_duck, spec.duck)
	if not spec.spatial:
		_ui_player.stream = _streams[key]
		_ui_player.volume_db = spec.volume_db
		_ui_player.pitch_scale = pitch
		_ui_player.play()
		return
	var idx := _free_voice()
	var player: AudioStreamPlayer3D = _pool[idx]
	_pool_t[idx] = now
	player.stream = _streams[key]
	player.volume_db = spec.volume_db
	player.unit_size = spec.unit_size
	player.pitch_scale = pitch
	player.global_position = at
	player.play()

func _setup_buses() -> void:
	_bus_music = _ensure_bus("Music", -3.0)
	_bus_sfx = _ensure_bus("SFX", 0.0)
	_music_base_db = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(_bus_music))
	# protect against stacked layers clipping: limiter on Master if the project hasn't set one up
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -0.8
		AudioServer.add_bus_effect(0, limiter)

func _ensure_bus(bus_name: String, db: float) -> String:
	if AudioServer.get_bus_index(bus_name) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
		AudioServer.set_bus_volume_db(i, db)
	return bus_name

## Why `stream` cannot serve bank file `file`, or "" when it can. Every .ogg is a looping stem or a stinger.
static func stream_problem(file: String, stream: Resource) -> String:
	if file.ends_with(".ogg") and not stream is AudioStreamOggVorbis:
		return "is not an AudioStreamOggVorbis"
	if not stream is AudioStream:
		return "is not an AudioStream"
	return ""

func _request(file: String) -> void:
	var path := Catalog.BANK_DIR + file
	if not ResourceLoader.exists(path):
		_load_failures[file] = "missing %s (import audio in Godot)" % path
	elif ResourceLoader.load_threaded_request(path) == OK:
		_loading.append(file)
	else:
		_load_failures[file] = "could not start loading %s" % path

func _poll_loading() -> void:
	var still: Array[String] = []
	for file in _loading:
		var path := Catalog.BANK_DIR + file
		match ResourceLoader.load_threaded_get_status(path):
			ResourceLoader.THREAD_LOAD_LOADED:
				var stream := ResourceLoader.load_threaded_get(path)
				var problem := stream_problem(file, stream)
				if problem.is_empty():
					_streams[file] = stream
				else:
					_load_failures[file] = "%s %s" % [path, problem]
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				still.append(file)
			_:
				_load_failures[file] = "failed to load %s" % path
	_loading = still
	if _loading.is_empty():
		_settle_bank()

## Runs once every request has finished: the bank is ready only if the whole catalog loaded.
func _settle_bank() -> void:
	for key in _catalog.paths:
		if not _streams.has(key) and not _load_failures.has(key):
			_load_failures[key] = "not loaded"
	if _load_failures.is_empty():
		_build_music()
		return
	_bank = Bank.FAILED
	for key in _load_failures:
		push_error("score.gd: %s: %s" % [key, _load_failures[key]])
	push_error("score.gd: %d required audio asset(s) unavailable; the score will not start" % _load_failures.size())

func _build_music() -> void:
	for id in _catalog.stems:
		var stream: AudioStreamOggVorbis = _streams[_catalog.stems[id]]
		stream.loop = true
		var stem := Stem.new()
		stem.player = AudioStreamPlayer.new()
		stem.player.bus = _bus_music
		stem.player.volume_db = FADE_FLOOR_DB
		stem.player.stream = stream
		add_child(stem.player)
		_stems[id] = stem
	_bank = Bank.READY
	# The pad's transport runs even while its mix is inactive.
	_start_stem(Catalog.CLOCK_STEM)
	if requested_phase != Catalog.Phase.UNSET:
		_schedule_phase(requested_phase)

func _start_stem(id: Catalog.StemId) -> void:
	var player := _stems[id].player
	if player.playing:
		return
	var clock := _stems[Catalog.CLOCK_STEM].player
	var position := 0.0
	var length := player.stream.get_length()
	if clock.playing and length > 0.0:
		position = fmod(_clock_position(clock), length)
	player.play(position)

func _clock_position(clock: AudioStreamPlayer) -> float:
	return clock.get_playback_position() + AudioServer.get_time_since_last_mix()

func _time_to_beat() -> float:
	var clock := _stems[Catalog.CLOCK_STEM].player
	if not clock.playing:
		return -1.0
	return _catalog.beat_seconds - fmod(_clock_position(clock), _catalog.beat_seconds)

func _apply(phase: Catalog.Phase) -> void:
	playing_phase = phase
	var spec := _catalog.phases[phase]
	for id in _stems:
		var stem := _stems[id]
		stem.active = spec.levels.has(id)
		stem.target = spec.levels.get(id, FADE_FLOOR_DB)
		stem.rate = absf(stem.target - stem.gain) / spec.fade
		if stem.active:
			_start_stem(id)
	if _stinger_fade:
		_stinger_fade.kill()
	if spec.stinger != null:
		_sting_player.stream = _streams[spec.stinger]
		_sting_player.volume_db = -2.0
		_sting_player.play()
	elif _sting_player.playing:
		_stinger_fade = create_tween()
		_stinger_fade.tween_property(_sting_player, "volume_db", FADE_FLOOR_DB, 1.5)
		_stinger_fade.tween_callback(_sting_player.stop)

func _free_voice() -> int:
	var oldest := 0
	var oldest_t := 1e30
	for i in POOL_SIZE:
		var p: AudioStreamPlayer3D = _pool[i]
		if not p.playing:
			return i
		if _pool_t[i] < oldest_t:
			oldest_t = _pool_t[i]; oldest = i
	return oldest

func _process(delta: float) -> void:
	if _down: return
	if _bank == Bank.LOADING:
		_poll_loading()
	if _bank != Bank.READY:
		return
	if _queued != Catalog.Phase.UNSET:
		_queue_t -= delta
		if _queue_t <= 0.0:
			var phase := _queued
			_queued = Catalog.Phase.UNSET
			_apply(phase)
	for id in _stems:
		var stem := _stems[id]
		if stem.gain != stem.target:
			stem.gain = move_toward(stem.gain, stem.target, stem.rate * delta)
			stem.player.volume_db = stem.gain
		if not stem.active and stem.gain == stem.target and id != Catalog.CLOCK_STEM and stem.player.playing:
			stem.player.stop()
	if _duck < 0.0:
		_duck = move_toward(_duck, 0.0, 9.0 * delta)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(_bus_music), _music_base_db + _duck)
