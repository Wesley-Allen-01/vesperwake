extends Node3D
# Headless-friendly audio test: captures Master (pre- and post-limiter) per phase and reports stats.
var score
var cat: Dictionary
var cap_post: AudioEffectCapture
var cap_pre: AudioEffectCapture
var out := {"failures": [], "phases": {}, "loops": {}}

func fail(msg: String) -> void:
	out["failures"].append(msg)
	push_error("AUDIO FIXTURE FAIL: " + msg)

func _ready() -> void:
	var cam := Camera3D.new(); add_child(cam)
	var Score = load("res://sound/score.gd")
	cat = Score.catalog()
	score = Score.new(); add_child(score)
	# capture taps: pre-limiter at index 0, post-limiter at end
	AudioServer.add_bus_effect(0, AudioEffectCapture.new())
	cap_post = AudioServer.get_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	cap_pre = AudioEffectCapture.new(); cap_pre.buffer_length = 0.5
	cap_post.buffer_length = 0.5
	AudioServer.add_bus_effect(0, cap_pre, 0)
	out["master_effects"] = AudioServer.get_bus_effect_count(0)
	out["mix_rate"] = AudioServer.get_mix_rate()
	run()

func master_limiter() -> AudioEffectHardLimiter:
	for i in AudioServer.get_bus_effect_count(0):
		var e := AudioServer.get_bus_effect(0, i)
		if e is AudioEffectHardLimiter: return e
	return null

func drain(c: AudioEffectCapture, acc: Array) -> void:
	var n := c.get_frames_available()
	if n > 0:
		acc.append_array(c.get_buffer(n))

func stats(frames: Array, rate: float) -> Dictionary:
	var n := frames.size()
	if n == 0: return {"frames": 0}
	var peak := 0.0; var sq := 0.0; var clip := 0; var nan := 0
	var win := int(rate * 0.25); var cur := 0; var longest_sil := 0; var sil_run := 0
	var wsq := 0.0; var wn := 0; var min_win := 1e9; var max_win := 0.0
	var wins_sil := 0
	for f in frames:
		var v: Vector2 = f
		var a := maxf(absf(v.x), absf(v.y))
		if is_nan(v.x) or is_nan(v.y): nan += 1; continue
		peak = maxf(peak, a); sq += (v.x*v.x + v.y*v.y) * 0.5
		if a >= 0.999: clip += 1
		if a < 0.0003: sil_run += 1; longest_sil = maxi(longest_sil, sil_run)
		else: sil_run = 0
		wsq += (v.x*v.x + v.y*v.y) * 0.5; wn += 1
		if wn >= win:
			var r := sqrt(wsq / wn); min_win = minf(min_win, r); max_win = maxf(max_win, r)
			if r < 0.0003: wins_sil += 1
			wsq = 0.0; wn = 0
	return {"frames": n, "sec": snappedf(n / rate, 0.01), "peak": snappedf(peak, 0.0001),
		"peak_db": snappedf(20.0 * log(maxf(peak, 1e-9)) / log(10.0), 0.1),
		"rms_db": snappedf(10.0 * log(maxf(sq / n, 1e-12)) / log(10.0), 0.1),
		"clip_frames": clip, "nan": nan,
		"longest_silence_s": snappedf(longest_sil / rate, 0.01),
		"min_win_rms": snappedf(min_win, 0.00001), "max_win_rms": snappedf(max_win, 0.00001), "silent_250ms_windows": wins_sil}

func record(secs: float, post: Array, pre: Array) -> void:
	var t := 0.0
	while t < secs:
		await get_tree().process_frame
		t += get_process_delta_time()
		drain(cap_post, post); drain(cap_pre, pre)

func phase(name: String, secs: float, fx_script: Array = []) -> void:
	score.set_phase(name)
	var post := []; var pre := []
	var t0 := Time.get_ticks_msec()
	var fx_i := 0
	var t := 0.0
	while t < secs:
		await get_tree().process_frame
		t += get_process_delta_time()
		while fx_i < fx_script.size() and fx_script[fx_i][0] <= t:
			score.play_fx(fx_script[fx_i][1], fx_script[fx_i][2]); fx_i += 1
		drain(cap_post, post); drain(cap_pre, pre)
	var r := AudioServer.get_mix_rate()
	out["phases"][name] = {"post_limiter": stats(post, r), "pre_limiter": stats(pre, r), "wall_s": snappedf((Time.get_ticks_msec()-t0)/1000.0, 0.01)}

# Characterize live transitions and routing through the same calls gameplay makes.
func check_live_mix() -> void:
	var pad: AudioStreamPlayer = score.stem_player("pad")
	var drums: AudioStreamPlayer = score.stem_player("drums")
	var beat := 60.0 / 128.0
	await wait_past_beat(pad, beat)
	score.set_phase("combat")
	if drums.playing: fail("combat started before the next beat")
	var deadline := Time.get_ticks_msec() + 1000
	while not drums.playing and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	var offset := fposmod(pad.get_playback_position() + AudioServer.get_time_since_last_mix(), beat)
	if not drums.playing or minf(offset, beat - offset) > 0.08:
		fail("combat did not start on the next beat")

	var boss_drums: AudioStreamPlayer = score.stem_player("boss_drums")
	await wait_past_beat(pad, beat)
	score.set_phase("boss")
	score.set_phase("flight")
	var post := []
	var pre := []
	await record(beat + 0.1, post, pre)
	if boss_drums.playing: fail("immediate flight phase did not cancel queued boss")

	var bus := AudioServer.get_bus_index("Music")
	var baseline := AudioServer.get_bus_volume_db(bus)
	score.play_fx("evolve", Vector3(0, 0, -10))
	await record(0.08, post, pre)
	if AudioServer.get_bus_volume_db(bus) >= baseline - 1.0: fail("evolve did not duck music")
	await record(0.5, post, pre)
	if not is_equal_approx(AudioServer.get_bus_volume_db(bus), baseline):
		fail("music gain did not recover")

	AudioServer.set_bus_mute(bus, true)
	await record(1.0, post, pre) # let the preceding cue decay before measuring pan
	for side in [-1.0, 1.0]:
		cap_pre.clear_buffer()
		pre.clear()
		score.play_fx("shot", Vector3(side * 8.0, 0, -6))
		await record(0.25, post, pre)
		var energy := Vector2.ZERO
		for f: Vector2 in pre:
			energy += f * f
		if side * (energy.y - energy.x) <= 0.1:
			fail("spatial shot did not pan toward %s" % side)
		await record(0.6, post, pre)
	AudioServer.set_bus_mute(bus, false)

func wait_past_beat(pad: AudioStreamPlayer, beat: float) -> void:
	var deadline := Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < deadline:
		var offset := fposmod(pad.get_playback_position() + AudioServer.get_time_since_last_mix(), beat)
		if offset > beat * 0.2 and offset < beat * 0.5:
			return
		await get_tree().process_frame
	fail("pad clock did not advance")

func run() -> void:
	# 1) wait for async load
	var t0 := Time.get_ticks_msec()
	while not score.is_ready() and not score.has_failed() and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	out["music_ready"] = score.is_ready()
	out["load_ms"] = Time.get_ticks_msec() - t0
	out["streams_loaded"] = score.loaded_count()
	out["streams_expected"] = cat["paths"].size()
	var missing := []
	for k in cat["paths"]:
		if not score._streams.has(k): missing.append(k)
	out["missing"] = missing
	out["load_failures"] = score.load_failures()
	out["limiter_on_master"] = master_limiter() != null
	if not score.is_ready():
		# Nothing below can run without the full bank: report what is wrong and stop.
		check_results()
		finish()
		return
	var info := {}
	for s in cat["stems"]:
		var st = score._streams.get(s)
		if st: info[s] = {"loop": st.loop, "len": snappedf(st.get_length(), 0.01)}
	out["stems"] = info
	# discard startup audio
	var junk := []; drain(cap_post, junk); drain(cap_pre, junk)

	await check_live_mix()

	var P := Vector3(0, 0, -20)
	await phase("menu", 8.0, [[1.0, "ui", Vector3.ZERO], [3.0, "ui", Vector3.ZERO]])
	var fl := [[1.0, "launch", P], [4.0, "boost", P], [7.0, "shot", P]]
	await phase("flight", 10.0, fl)
	# dense combat: heavy simultaneous FX
	var cb := []
	for i in 60:
		var tt := 0.5 + i * 0.12
		var ps := Vector3(randf_range(-30,30), randf_range(-10,10), randf_range(-60,-5))
		cb.append([tt, "shot", Vector3(0,0,-3)]); cb.append([tt, "enemy_shot", ps]); cb.append([tt+0.03, "hit", ps])
		if i % 3 == 0: cb.append([tt+0.05, "kill", ps])
		if i % 20 == 5: cb.append([tt, "damage", Vector3(0,0,-1)])
	cb.append([3.0, "evolve", Vector3.ZERO]); cb.append([6.0, "boost", Vector3.ZERO])
	cb.sort_custom(func(a, b): return a[0] < b[0])
	await phase("combat", 10.0, cb)
	var bs := []
	for i in 40:
		var tt := 1.0 + i * 0.2
		var ps := Vector3(randf_range(-40,40), randf_range(-15,15), randf_range(-120,-10))
		bs.append([tt, "shot", Vector3(0,0,-3)]); bs.append([tt, "hit", ps]); bs.append([tt+0.05, "kill", ps])
	bs.append([0.2, "boss", Vector3(0,0,-150)]); bs.append([4.0, "damage", Vector3(0,0,-1)]); bs.append([6.0, "evolve", Vector3.ZERO]); bs.append([8.0, "boss", Vector3(0,0,-150)])
	bs.sort_custom(func(a, b): return a[0] < b[0])
	await phase("boss", 12.0, bs)
	await phase("victory", 8.0)
	await phase("defeat", 6.0)

	# loop test: each stem seeked 0.6 s before end, captured via solo on a temp bus is overkill;
	# instead verify wrap by playback position going backwards while playing.
	score.set_phase("menu")
	for s in cat["stems"]:
		var p: AudioStreamPlayer = score.stem_player(s)
		p.volume_db = -20.0; p.bus = "Music"
		p.stop(); p.play(maxf(p.stream.get_length() - 0.6, 0.0))
		var wrapped := false; var last := p.get_playback_position(); var tt := 0.0
		while tt < 2.0:
			await get_tree().process_frame
			tt += get_process_delta_time()
			var pos := p.get_playback_position()
			if p.playing and pos < last - 0.3: wrapped = true
			last = pos
		out["loops"][s] = {"wrapped": wrapped, "still_playing": p.playing}
		p.stop()
	score.play_fx("boss", Vector3(0, 0, -10))
	score.shutdown()
	var shutdown_post := []
	var shutdown_pre := []
	await record(0.15, shutdown_post, shutdown_pre)
	shutdown_pre.clear()
	await record(0.25, shutdown_post, shutdown_pre)
	if shutdown_pre.is_empty() or stats(shutdown_pre, AudioServer.get_mix_rate())["peak"] > 0.0001:
		fail("audio remained after shutdown")
	check_results()
	finish()

# Explicit pass/fail checks over the collected measurements.
func check_results() -> void:
	if not out.get("music_ready", false): fail("score never became ready")
	for m in out["missing"]: fail("missing stream: %s (%s)" % [m, out["load_failures"].get(m, "no reason recorded")])
	if not out.get("limiter_on_master", false): fail("Master has no AudioEffectHardLimiter")
	if not out["missing"].is_empty() or not out.get("music_ready", false):
		return
	if out["streams_loaded"] != out["streams_expected"]:
		fail("loaded %d of %d expected streams" % [out["streams_loaded"], out["streams_expected"]])
	for s in cat["stems"]:
		var l: Dictionary = out["loops"].get(s, {})
		if not l.get("wrapped", false): fail("stem '%s' did not wrap" % s)
		if not l.get("still_playing", false): fail("stem '%s' stopped after wrapping" % s)
	for ph in out["phases"]:
		var post: Dictionary = out["phases"][ph]["post_limiter"]
		if int(post.get("frames", 0)) == 0: fail("phase '%s' captured no frames" % ph); continue
		if int(post["nan"]) > 0: fail("phase '%s' has %d non-finite frames" % [ph, post["nan"]])
		if int(post["clip_frames"]) > 0: fail("phase '%s' clips after the limiter (%d frames)" % [ph, post["clip_frames"]])
		if float(post["peak"]) < 0.001: fail("phase '%s' is silent (peak %s)" % [ph, post["peak"]])

func finish() -> void:
	out["passed"] = out["failures"].is_empty()
	var f := FileAccess.open("user://audio_report.json", FileAccess.WRITE)
	if f == null:
		push_error("AUDIO FIXTURE FAIL: cannot write report (error %d)" % FileAccess.get_open_error())
		get_tree().quit(1)
		return
	f.store_string(JSON.stringify(out, "  "))
	f.close()
	print("REPORT_PATH ", ProjectSettings.globalize_path("user://audio_report.json"))
	print("REPORT_JSON ", JSON.stringify(out))
	print("AUDIO PASS" if out["passed"] else "AUDIO FAIL: %s" % JSON.stringify(out["failures"]))
	get_tree().quit(0 if out["passed"] else 1)
