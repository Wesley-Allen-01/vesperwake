extends Node
## VESPERWAKE adaptive score + positional FX.
## Usage: var s = load("res://sound/score.gd").new(); add_child(s)
##   s.set_phase("menu"|"flight"|"combat"|"boss"|"victory"|"defeat")
##   s.play_fx("shot"|"enemy_shot"|"hit"|"kill"|"boost"|"evolve"|"damage"|"boss"|"launch"|"ui", world_pos)
## Everything is pre-baked (sound/tools/*.py): 12 looping stems at 128 BPM share one clock and are
## cross-faded per phase; assets stream in on a background thread so startup never hitches.

const DIR := "res://sound/bank/"
const SIL := -60.0
const BEAT := 60.0 / 128.0
const STEMS := ["pad", "air", "bells", "pulse", "drums", "bass", "arp", "strings", "brass", "boss_drone", "boss_choir", "boss_drums"]
# per-phase stem levels (dB), same order as STEMS
const MIX := {
	"menu":    [-3.0, -9.0, -7.0, SIL, SIL, SIL, SIL, SIL, SIL, SIL, SIL, SIL],
	"flight":  [-5.0, -8.0, -9.0, -16.0, SIL, SIL, SIL, SIL, SIL, SIL, SIL, SIL],
	"combat":  [-16.0, SIL, -22.0, SIL, -5.0, -6.0, -8.0, -8.0, -7.0, SIL, SIL, SIL],
	"boss":    [SIL, -14.0, SIL, SIL, SIL, SIL, SIL, SIL, SIL, -4.0, -6.0, -4.0],
	"victory": [-6.0, -12.0, -6.0, SIL, SIL, SIL, SIL, SIL, SIL, SIL, SIL, SIL],
	"defeat":  [SIL, -10.0, SIL, SIL, SIL, SIL, SIL, SIL, SIL, SIL, SIL, SIL],
}
const FADE := {"menu": 3.0, "flight": 4.5, "combat": 1.3, "boss": 2.2, "victory": 2.5, "defeat": 1.5}
const STINGER := {"victory": "victory", "defeat": "defeat"}

# kind -> [files, volume_db, unit_size (distance of 0 dB), cooldown_s, pitch_jitter, duck_db]
const FX := {
	"shot":       [["sfx_shot_0", "sfx_shot_1", "sfx_shot_2"], -6.0, 14.0, 0.035, 0.06, 0.0],
	"enemy_shot": [["sfx_enemy_shot_0", "sfx_enemy_shot_1", "sfx_enemy_shot_2"], -4.0, 60.0, 0.05, 0.08, 0.0],
	"hit":        [["sfx_hit_0", "sfx_hit_1", "sfx_hit_2"], -4.0, 70.0, 0.035, 0.07, 0.0],
	"kill":       [["sfx_kill_0", "sfx_kill_1", "sfx_kill_2"], -2.0, 150.0, 0.06, 0.05, 2.0],
	"boost":      [["sfx_boost"], -5.0, 16.0, 0.3, 0.02, 0.0],
	"evolve":     [["sfx_evolve"], -3.0, 20.0, 0.5, 0.0, 3.0],
	"damage":     [["sfx_damage_0", "sfx_damage_1"], -3.0, 14.0, 0.12, 0.05, 3.0],
	"boss":       [["sfx_boss"], 0.0, 350.0, 0.5, 0.0, 5.0],
	"launch":     [["sfx_launch"], -3.0, 30.0, 1.0, 0.0, 0.0],
	"ui":         [["sfx_ui"], -8.0, 1.0, 0.04, 0.03, 0.0],
}
const POOL_SIZE := 28

## The full set of audio the score requires, keyed by stream id: {"stems": [ids in MIX order],
## "paths": {id: res:// path}}. Tests derive their expectations from this, not from copies.
static func catalog() -> Dictionary:
	var paths := {}
	for s in STEMS:
		paths[s] = DIR + s + ".ogg"
	for k in FX:
		for f in FX[k][0]:
			paths[f] = DIR + f + ".wav"
	for k in STINGER:
		paths[STINGER[k]] = DIR + STINGER[k] + ".ogg"
	return {"stems": STEMS, "paths": paths}

var phase := ""
var _bus_music := "Music"
var _bus_sfx := "SFX"
var _music_base_db := 0.0
var _duck := 0.0

var _stem_streams: Array = []
var _players: Array = []        # AudioStreamPlayer per stem (created once loaded)
var _cur: PackedFloat32Array = PackedFloat32Array()
var _tgt: PackedFloat32Array = PackedFloat32Array()
var _rate: PackedFloat32Array = PackedFloat32Array()
enum Bank { LOADING, READY, FAILED }
var _bank := Bank.LOADING
var _load_failures := {}        # stream id -> why it could not be used
var _want := ""                 # phase requested before loading finished
var _queued := ""               # phase waiting for next beat
var _queue_t := 0.0

var _streams := {}              # name -> AudioStream (sfx, stingers)
var _loading: Array = []        # [path, key]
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
	var paths: Dictionary = catalog()["paths"]
	for key in paths:
		_request(paths[key], key)
	_cur.resize(STEMS.size()); _tgt.resize(STEMS.size()); _rate.resize(STEMS.size())
	_cur.fill(SIL); _tgt.fill(SIL); _rate.fill(0.0)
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
	_down = true
	# Release every stream so quitting leaves no playbacks or resources alive.
	for c in get_children():
		if c is AudioStreamPlayer or c is AudioStreamPlayer3D:
			c.stop()
			c.stream = null
			remove_child(c)
			c.free()
	_players.clear()
	_pool.clear()
	_streams.clear()
	_stem_streams.clear()
	_loading.clear()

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

## The player that voices one stem, or null until the music is built.
func stem_player(id: String) -> AudioStreamPlayer:
	var i := STEMS.find(id)
	if i == -1 or i >= _players.size():
		return null
	return _players[i]

func set_phase(p: String) -> void:
	if _down: return
	if not MIX.has(p):
		push_warning("score.gd: unknown phase '%s'" % p)
		return
	if not is_ready():
		_want = p
		phase = p
		return
	if p == phase and _queued == "":
		return
	phase = p
	# lock cuts to the next beat so layers land in time (never wait on calm/exit phases)
	var wait := 0.0
	if p == "combat" or p == "boss":
		wait = _time_to_beat()
	if wait > 0.02:
		_queued = p; _queue_t = wait
	else:
		_queued = ""
		_apply(p)

func play_fx(kind: String, at: Vector3 = Vector3.ZERO) -> void:
	if _down: return
	if not FX.has(kind):
		return
	var d: Array = FX[kind]
	var now := Time.get_ticks_msec() / 1000.0
	if _last.has(kind) and now - float(_last[kind]) < float(d[3]):
		return
	var names: Array = d[0]
	var key: String = names[_rng.randi() % names.size()]
	if not _streams.has(key):
		return
	_last[kind] = now
	var jit: float = d[4]
	var pitch := 1.0 + _rng.randf_range(-jit, jit)
	if float(d[5]) > 0.0:
		_duck = minf(_duck, -float(d[5]))
	if kind == "ui":
		_ui_player.stream = _streams[key]; _ui_player.volume_db = d[1]; _ui_player.pitch_scale = pitch
		_ui_player.play()
		return
	var idx := _free_voice(now)
	var p: AudioStreamPlayer3D = _pool[idx]
	_pool_t[idx] = now
	p.stream = _streams[key]
	p.volume_db = d[1]
	p.unit_size = d[2]
	p.pitch_scale = pitch
	p.global_position = at
	p.play()

# ---------------------------------------------------------------- internals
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

func _request(path: String, key: String) -> void:
	if not ResourceLoader.exists(path):
		_load_failures[key] = "missing %s (open the project once in Godot to import audio)" % path
		return
	if ResourceLoader.load_threaded_request(path) == OK:
		_loading.append([path, key])
	else:
		_load_failures[key] = "could not start loading %s" % path

func _poll_loading() -> void:
	var still: Array = []
	for e in _loading:
		var st := ResourceLoader.load_threaded_get_status(e[0])
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var res = ResourceLoader.load_threaded_get(e[0])
			if STEMS.has(e[1]) and not res is AudioStreamOggVorbis:
				_load_failures[e[1]] = "%s is not an AudioStreamOggVorbis" % e[0]
			elif res is AudioStream:
				_streams[e[1]] = res
			else:
				_load_failures[e[1]] = "%s is not an AudioStream" % e[0]
		elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			still.append(e)
		else:
			_load_failures[e[1]] = "failed to load %s" % e[0]
	_loading = still
	if _loading.is_empty():
		_settle_bank()

## Runs once every request has finished: the bank is ready only if the whole catalog loaded.
func _settle_bank() -> void:
	for key in catalog()["paths"]:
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
	for i in STEMS.size():
		var s: AudioStreamOggVorbis = _streams[STEMS[i]]
		s.loop = true
		var p := AudioStreamPlayer.new()
		p.bus = _bus_music
		p.volume_db = SIL
		p.stream = s
		add_child(p)
		_players.append(p)
	_bank = Bank.READY
	# pad is the master clock: it always runs (silent when unused) so stems can join in sync
	_start_stem(0)
	if _want != "":
		var w := _want
		_want = ""; phase = ""
		set_phase(w)

func _start_stem(i: int) -> void:
	var p: AudioStreamPlayer = _players[i]
	if p.stream == null or p.playing:
		return
	var pos := 0.0
	var ref: AudioStreamPlayer = _players[0]
	if i != 0 and ref.playing:
		var len_i := p.stream.get_length()
		if len_i > 0.0:
			pos = fmod(ref.get_playback_position() + AudioServer.get_time_since_last_mix(), len_i)
	p.play(pos)

func _time_to_beat() -> float:
	var ref: AudioStreamPlayer = _players[0]
	if not ref.playing:
		return 0.0
	var pos := ref.get_playback_position() + AudioServer.get_time_since_last_mix()
	return BEAT - fmod(pos, BEAT)

func _apply(p: String) -> void:
	var m: Array = MIX[p]
	var t: float = FADE[p]
	for i in STEMS.size():
		_tgt[i] = m[i]
		_rate[i] = absf(_tgt[i] - _cur[i]) / maxf(t, 0.05)
		if m[i] > SIL + 1.0:
			_start_stem(i)
	if STINGER.has(p) and _streams.has(STINGER[p]):
		_sting_player.stream = _streams[STINGER[p]]
		_sting_player.volume_db = -2.0
		_sting_player.play()
	elif _sting_player.playing:
		var tw := create_tween()
		tw.tween_property(_sting_player, "volume_db", SIL, 1.5)
		tw.tween_callback(_sting_player.stop)

func _free_voice(now: float) -> int:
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
	if _queued != "":
		_queue_t -= delta
		if _queue_t <= 0.0:
			var q := _queued
			_queued = ""
			_apply(q)
	for i in STEMS.size():
		if _cur[i] == _tgt[i]:
			continue
		var step := _rate[i] * delta
		_cur[i] = move_toward(_cur[i], _tgt[i], step)
		var p: AudioStreamPlayer = _players[i]
		p.volume_db = _cur[i]
		if i != 0 and _cur[i] <= SIL + 0.5 and _tgt[i] <= SIL + 0.5:
			p.stop()
	# music ducking under big FX, released smoothly
	if _duck < 0.0:
		_duck = move_toward(_duck, 0.0, 9.0 * delta)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(_bus_music), _music_base_db + _duck)
	elif _duck == 0.0:
		pass
