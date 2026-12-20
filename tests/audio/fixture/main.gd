extends Node3D
# Headless-friendly audio test: captures Master (pre- and post-limiter) per phase and reports stats.
const Score = preload("res://sound/score.gd")
const Catalog = preload("res://sound/score_catalog.gd")

var score: Score
var cap_post: AudioEffectCapture
var cap_pre: AudioEffectCapture
var out := {"failures": [], "phases": {}, "loops": {}}

func fail(msg: String) -> void:
	out["failures"].append(msg)
	push_error("AUDIO FIXTURE FAIL: " + msg)

func _ready() -> void:
	var cam := Camera3D.new(); add_child(cam)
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

func phase(id: Catalog.Phase, secs: float, fx_script: Array = []) -> void:
	score.set_phase(id)
	var name: String = Catalog.Phase.find_key(id).to_lower()
	var positions: Dictionary[Catalog.StemId, float] = {}
	var observe_for := secs
	var post := []; var pre := []
	var t0 := Time.get_ticks_msec()
	var fx_i := 0
	var t := 0.0
	while t < observe_for:
		await get_tree().process_frame
		t += get_process_delta_time()
		for stem in score.stem_ids():
			var state := score.stem_state(stem)
			if not state["active"] or not state["playing"]:
				continue
			if not positions.has(stem) and not out["loops"].has(stem_name(stem)):
				# The Dummy driver mixes about 12% slower than frame time, so budget a loop plus slack.
				observe_for = maxf(observe_for, t + float(state["length"]) * 1.25 + 0.5)
			var position: float = state["position"]
			if positions.has(stem) and position < positions[stem] - 0.3:
				out["loops"][stem_name(stem)] = {"wrapped": true, "still_playing": true}
			positions[stem] = position
		while fx_i < fx_script.size() and fx_script[fx_i][0] <= t:
			score.play_fx(fx_script[fx_i][1], fx_script[fx_i][2]); fx_i += 1
		drain(cap_post, post); drain(cap_pre, pre)
	var r := AudioServer.get_mix_rate()
	out["phases"][name] = {"post_limiter": stats(post, r), "pre_limiter": stats(pre, r), "wall_s": snappedf((Time.get_ticks_msec()-t0)/1000.0, 0.01)}

# Characterize live transitions and routing through the same calls gameplay makes.
func check_live_mix() -> void:
	var beat := score.beat_seconds()
	score.set_phase(Catalog.Phase.FLIGHT)
	await wait_past_beat(beat)
	score.set_phase(Catalog.Phase.COMBAT)
	if score.playing_phase != Catalog.Phase.FLIGHT or score.requested_phase != Catalog.Phase.COMBAT:
		fail("combat started before the next beat")
	var deadline := Time.get_ticks_msec() + 1000
	while score.playing_phase != Catalog.Phase.COMBAT and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	var offset := fposmod(clock_position() + AudioServer.get_time_since_last_mix(), beat)
	if score.playing_phase != Catalog.Phase.COMBAT or minf(offset, beat - offset) > 0.08:
		fail("combat did not start on the next beat")

	await wait_past_beat(beat)
	score.set_phase(Catalog.Phase.BOSS)
	score.set_phase(Catalog.Phase.FLIGHT)
	var post := []
	var pre := []
	await record(beat + 0.1, post, pre)
	if score.playing_phase != Catalog.Phase.FLIGHT or score.stem_state(Catalog.StemId.BOSS_DRUMS)["playing"]: fail("immediate flight phase did not cancel queued boss")

	var bus := AudioServer.get_bus_index("Music")
	var baseline := AudioServer.get_bus_volume_db(bus)
	score.play_fx(Catalog.Cue.EVOLVE, Vector3(0, 0, -10))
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
		score.play_fx(Catalog.Cue.SHOT, Vector3(side * 8.0, 0, -6))
		await record(0.25, post, pre)
		var energy := Vector2.ZERO
		for f: Vector2 in pre:
			energy += f * f
		if side * (energy.y - energy.x) <= 0.1:
			fail("spatial shot did not pan toward %s" % side)
		await record(0.6, post, pre)
	# UI stays centered even when gameplay supplies a world position.
	cap_pre.clear_buffer()
	pre.clear()
	score.play_fx(Catalog.Cue.UI, Vector3(8, 0, -6))
	await record(0.25, post, pre)
	var ui_energy := 0.0
	var stereo_difference := 0.0
	for frame: Vector2 in pre:
		ui_energy += frame.length_squared()
		stereo_difference += pow(frame.x - frame.y, 2.0)
	if ui_energy <= 0.1 or stereo_difference > ui_energy * 0.01:
		fail("UI cue was silent or panned with its world position")
	AudioServer.set_bus_mute(bus, false)

func clock_position() -> float:
	return score.stem_state(Catalog.CLOCK_STEM)["position"]

func stem_name(id: Catalog.StemId) -> String:
	return Catalog.StemId.find_key(id).to_lower()

func wait_past_beat(beat: float) -> void:
	var deadline := Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < deadline:
		var offset := fposmod(clock_position() + AudioServer.get_time_since_last_mix(), beat)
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
	out["streams_expected"] = score.bank_files().size()
	out["missing"] = score.load_failures().keys()
	out["beat_seconds"] = score.beat_seconds()
	out["load_failures"] = score.load_failures()
	out["limiter_on_master"] = master_limiter() != null
	if not score.is_ready():
		# Nothing below can run without the full bank: report what is wrong and stop.
		check_results()
		finish()
		return
	var info := {}
	for id in score.stem_ids():
		var state := score.stem_state(id)
		info[stem_name(id)] = {"loop": state["loop"], "len": snappedf(state["length"], 0.01)}
	out["stems"] = info
	# discard startup audio
	var junk := []; drain(cap_post, junk); drain(cap_pre, junk)

	await check_live_mix()

	var P := Vector3(0, 0, -20)
	await phase(Catalog.Phase.MENU, 8.0, [[1.0, Catalog.Cue.UI, Vector3.ZERO], [3.0, Catalog.Cue.UI, Vector3.ZERO]])
	var fl := [[1.0, Catalog.Cue.LAUNCH, P], [4.0, Catalog.Cue.BOOST, P], [7.0, Catalog.Cue.SHOT, P]]
	await phase(Catalog.Phase.FLIGHT, 10.0, fl)
	# dense combat: heavy simultaneous FX
	var cb := []
	for i in 60:
		var tt := 0.5 + i * 0.12
		var ps := Vector3(randf_range(-30,30), randf_range(-10,10), randf_range(-60,-5))
		cb.append([tt, Catalog.Cue.SHOT, Vector3(0,0,-3)]); cb.append([tt, Catalog.Cue.ENEMY_SHOT, ps]); cb.append([tt+0.03, Catalog.Cue.HIT, ps])
		if i % 3 == 0: cb.append([tt+0.05, Catalog.Cue.KILL, ps])
		if i % 20 == 5: cb.append([tt, Catalog.Cue.DAMAGE, Vector3(0,0,-1)])
	cb.append([3.0, Catalog.Cue.EVOLVE, Vector3.ZERO]); cb.append([6.0, Catalog.Cue.BOOST, Vector3.ZERO])
	cb.sort_custom(func(a, b): return a[0] < b[0])
	await phase(Catalog.Phase.COMBAT, 10.0, cb)
	var bs := []
	for i in 40:
		var tt := 1.0 + i * 0.2
		var ps := Vector3(randf_range(-40,40), randf_range(-15,15), randf_range(-120,-10))
		bs.append([tt, Catalog.Cue.SHOT, Vector3(0,0,-3)]); bs.append([tt, Catalog.Cue.HIT, ps]); bs.append([tt+0.05, Catalog.Cue.KILL, ps])
	bs.append([0.2, Catalog.Cue.BOSS, Vector3(0,0,-150)]); bs.append([4.0, Catalog.Cue.DAMAGE, Vector3(0,0,-1)]); bs.append([6.0, Catalog.Cue.EVOLVE, Vector3.ZERO]); bs.append([8.0, Catalog.Cue.BOSS, Vector3(0,0,-150)])
	bs.sort_custom(func(a, b): return a[0] < b[0])
	await phase(Catalog.Phase.BOSS, 12.0, bs)
	await phase(Catalog.Phase.VICTORY, 8.0)
	await phase(Catalog.Phase.DEFEAT, 6.0)

	score.play_fx(Catalog.Cue.BOSS, Vector3(0, 0, -10))
	score.shutdown()
	var shutdown_post := []
	var shutdown_pre := []
	await record(0.5, shutdown_post, shutdown_pre) # drain mix already buffered ahead of the stop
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
	for id in score.stem_ids():
		var s := stem_name(id)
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
