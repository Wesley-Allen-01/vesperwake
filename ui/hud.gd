extends CanvasLayer
## VESPERWAKE title screen, menus and adaptive flight HUD.
## Everything is custom-drawn on one Control: a built-in vector stroke typeface for
## the logotype and menu labels, system mono/sans fonts (never bundled) for microtype.
## Contract: instantiate + add_child, call present(data) every frame, listen to
## item_chosen(index) / item_hovered(index). No other input is read.
##
## Optional extra keys (ignored if absent): heading (deg), vel_marker (Vector2 px),
## boss_name (String), mission (String), location (String), boss_exposed (bool: core open),
## warning (String: incoming-attack callout), guide (bool: pilot is lost, pulse the beacon cue),
## waypoint (Dictionary: pos Vector2 px, distance, on_screen, name, scan 0..1).
## Menu strings: "\t" splits label/value (rebind rows). A leading "#" makes a section heading.

signal item_chosen(index: int)
signal item_hovered(index: int)

const Power = preload("res://gameplay/power.gd")
const INK := Color(0.016, 0.027, 0.043)
const ICE := Color(0.68, 0.94, 0.98)
const CYAN := Color(0.37, 0.85, 0.91)
const TURQ := Color(0.16, 0.82, 0.76)
const CORAL := Color(1.0, 0.42, 0.33)
const CORAL_HOT := Color(1.0, 0.60, 0.45)
const DIM := Color(0.40, 0.54, 0.60)
const FAINT := Color(0.16, 0.26, 0.31)
const GOLD := Color(1.0, 0.80, 0.50)

# Vector stroke typeface. Grid x 0..4, y 0..6 (y down). Tokens are "xy" digit pairs,
# strokes separated by "|". Advance = widest x of the glyph.
const GLYPH_SRC := {
	"A": "06 20 46|14 34", "B": "06 00 30 41 42 33 03|33 44 45 36 06",
	"C": "41 30 10 01 05 16 36 45", "D": "00 06 36 45 41 30 00",
	"E": "40 00 06 46|03 33", "F": "40 00 06|03 33",
	"G": "41 30 10 01 05 16 36 45 43 23", "H": "00 06|40 46|03 43",
	"I": "00 06", "J": "40 45 36 16 05", "K": "00 06|40 03 46",
	"L": "00 06 46", "M": "06 00 23 40 46", "N": "06 00 46 40",
	"O": "10 30 41 45 36 16 05 01 10", "P": "06 00 30 41 42 33 03",
	"Q": "10 30 41 45 36 16 05 01 10|34 46", "R": "06 00 30 41 42 33 03|23 46",
	"S": "41 30 10 01 02 13 33 44 45 36 16 05", "T": "00 40|20 26",
	"U": "00 05 16 36 45 40", "V": "00 26 40", "W": "00 16 23 36 40",
	"X": "00 46|40 06", "Y": "00 23 40|23 26", "Z": "00 40 06 46",
	"0": "10 30 41 45 36 16 05 01 10|05 41", "1": "11 20 26|16 36",
	"2": "01 10 30 41 42 06 46", "3": "00 40 22 43 45 36 06",
	"4": "30 03 43|30 36", "5": "40 00 02 33 44 45 36 06",
	"6": "40 10 01 05 16 36 45 44 33 03", "7": "00 40 16",
	"8": "10 30 41 42 33 13 02 01 10|13 04 05 16 36 45 44 33",
	"9": "06 36 45 41 30 10 01 02 13 43",
	"-": "03 23", ".": "05 06", ":": "02 03|05 06", "/": "06 40", "+": "03 43|22 24",
	"'": "00 01", "!": "20 24|25 26", ",": "15 06", "%": "40 06|00 10 11 01 00|35 45 46 36 35", "_": "06 46",
	"<": "40 03 46", ">": "00 43 06", "(": "20 02 06 26", ")": "20 42 46 26",
}

const HUD_MODES := ["flight", "combat", "boss"]
const LIST_MODES := ["menu", "options", "paused", "victory", "defeat"]

var _c: Control
var _d: Dictionary = {}
var _t := 0.0
var _w := 1280.0
var _h := 720.0
var _u := 1.0
var _mono: SystemFont
var _sans: SystemFont
var _glyphs := {}
var _rects: Array[Rect2] = []
var _hl: Array[float] = []
var _scroll := 0.0
var _scroll_target := 0.0
var _a := {"title": 0.0, "opts": 0.0, "pause": 0.0, "end": 0.0, "hud": 0.0, "boss": 0.0}
var _gt := {"title": 0.0, "opts": 0.0, "pause": 0.0, "end": 0.0, "hud": 0.0, "boss": 0.0}
var _mode := "menu"
var _phase := "menu"
var _mode_t := 0.0
var _hint_t := 0.0
var _sv := {"hull": 1.0, "shield": 1.0, "energy": 1.0, "boss_hp": 1.0}
var _gh := {"hull": 1.0, "shield": 1.0, "energy": 1.0, "boss_hp": 1.0}
var _seeded := false
var _lock := 0.0
var _has_sel := false
var _pw := Vector2.ZERO
var _smax := 120.0
var _msg := ""
var _msg_age := 0.0
var _msg_mt0 := 0.0
var _evo_prev := false
var _evo_t := 99.0
var _drift_prev := false
var _drift_t := 99.0
var _cam_prev := false
var _cam_t := 99.0
var _streaks: Array[Vector3] = []


func _init() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mono = SystemFont.new()
	_mono.font_names = PackedStringArray(["SF Mono", "Menlo", "Monaco", "Courier New"])
	_mono.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	_sans = SystemFont.new()
	_sans.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue", "SF Pro Text", "Arial"])
	_sans.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	_build_glyphs()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20417
	for i in 34:
		_streaks.append(Vector3(rng.randf() * TAU, rng.randf(), rng.randf_range(0.5, 1.0)))
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_all)
	_c.gui_input.connect(_on_gui_input)
	add_child(_c)


func _build_glyphs() -> void:
	for ch in GLYPH_SRC:
		var strokes: Array = []
		var maxx := 0.0
		for part in String(GLYPH_SRC[ch]).split("|"):
			var pts := PackedVector2Array()
			for tok in part.strip_edges().split(" ", false):
				var p := Vector2(float(tok.substr(0, 1).to_int()), float(tok.substr(1, 1).to_int()))
				pts.append(p)
				maxx = maxf(maxx, p.x)
			strokes.append(pts)
		_glyphs[ch] = {"s": strokes, "w": maxx}


# ---------------------------------------------------------------- data access

func _f(k: String, dflt := 0.0) -> float:
	var v = _d.get(k, dflt)
	if v is float or v is int:
		return float(v)
	return dflt


func _b(k: String, dflt := false) -> bool:
	var v = _d.get(k, dflt)
	if v is bool or v is int or v is float:
		return bool(v)
	return dflt


func _s(k: String, dflt := "") -> String:
	var v = _d.get(k, dflt)
	if v == null:
		return dflt
	return String(v)


func _v2(k: String, dflt := Vector2(-1, -1)) -> Vector2:
	var v = _d.get(k, dflt)
	if v is Vector2:
		return v
	return dflt


func present(data: Dictionary) -> void:
	var nm := String(data.get("mode", "menu"))
	var np := String(data.get("phase", "menu"))
	if nm != _mode:
		_mode_t = 0.0
	if np != _phase:
		_hint_t = 0.0
	var evo := bool(data.get("evolved", false))
	if _seeded and evo and not _evo_prev:
		_evo_t = 0.0
	_evo_prev = evo
	var dr := bool(data.get("drift", false))
	if _seeded and dr != _drift_prev:
		_drift_t = 0.0
	_drift_prev = dr
	var ck := bool(data.get("cockpit", false))
	if _seeded and ck != _cam_prev:
		_cam_t = 0.0
	_cam_prev = ck
	var msg := String(data.get("message", ""))
	if msg != _msg:
		_msg = msg
		_msg_age = 0.0
		var mt = data.get("message_time", 0.0)
		_msg_mt0 = float(mt) if (mt is float or mt is int) else 0.0
	_d = data
	_mode = nm
	_phase = np
	var items: Array = _d.get("menu_items", [])
	if _hl.size() != items.size():
		_hl.resize(items.size())
	if _c:
		var list_on := _mode in LIST_MODES and not _b("rebinding")
		_c.mouse_filter = Control.MOUSE_FILTER_STOP if list_on else Control.MOUSE_FILTER_IGNORE
	_has_sel = false
	for tv in _d.get("targets", []):
		if tv is Dictionary and bool(tv.get("selected", false)) and bool(tv.get("on_screen", true)):
			_has_sel = true
	if not _seeded:
		for k in _sv:
			_sv[k] = _f(k, 1.0)
			_gh[k] = _sv[k]
		_seeded = true


func _on_gui_input(ev: InputEvent) -> void:
	if not (_mode in LIST_MODES):
		return
	if ev is InputEventMouseMotion:
		var i := _hit((ev as InputEventMouseMotion).position)
		if i >= 0:
			item_hovered.emit(i)
	elif ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var i := _hit(mb.position)
			if i >= 0:
				item_chosen.emit(i)


func _hit(p: Vector2) -> int:
	for i in range(_rects.size() - 1, -1, -1):
		if _rects[i].has_point(p):
			return i
	return -1


# ---------------------------------------------------------------- per-frame state

func _group_targets() -> Dictionary:
	var hud_phase: bool = _phase in HUD_MODES
	var hv := 0.0
	if _mode in HUD_MODES:
		hv = 1.0
	elif (_mode == "paused" or _mode == "options") and hud_phase:
		hv = 0.07
	return {
		"title": 1.0 if _mode == "menu" else 0.0,
		"opts": 1.0 if _mode == "options" else 0.0,
		"pause": 1.0 if _mode == "paused" else 0.0,
		"end": 1.0 if (_mode == "victory" or _mode == "defeat") else 0.0,
		"hud": hv,
		"boss": 1.0 if (_phase == "boss" and _mode in HUD_MODES) else 0.0,
	}


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_t += delta
	_mode_t += delta
	_msg_age += delta
	_evo_t += delta
	_drift_t += delta
	_cam_t += delta
	if _mode in HUD_MODES:
		_hint_t += delta
	var tg := _group_targets()
	for k in _a.keys():
		var tv: float = tg[k]
		var cur: float = _a[k]
		cur = lerpf(cur, tv, 1.0 - exp(-delta * (6.0 if tv > cur else 9.0)))
		if absf(cur - tv) < 0.004:
			cur = tv
		_a[k] = cur
		if cur > 0.004:
			_gt[k] += delta
		else:
			_gt[k] = 0.0
	for k in _sv.keys():
		var target := _f(k, _sv[k])
		_sv[k] = lerpf(_sv[k], target, 1.0 - exp(-delta * 10.0))
		_gh[k] = maxf(_sv[k], _gh[k] - delta * 0.22)
	_lock = move_toward(_lock, 1.0 if _has_sel else 0.0, delta * 3.5)
	var pt := Vector2.ZERO
	match _s("power", Power.label(Power.Mode.BALANCED)):
		Power.LABELS[Power.Mode.ENGINES]: pt = Vector2(0.0, -0.8)
		Power.LABELS[Power.Mode.SHIELDS]: pt = Vector2(-0.7, 0.4)
		Power.LABELS[Power.Mode.WEAPONS]: pt = Vector2(0.7, 0.4)
	_pw = _pw.lerp(pt, 1.0 - exp(-delta * 9.0))
	_smax = maxf(maxf(_smax - delta * 4.0, 120.0), _f("speed"))
	var items: Array = _d.get("menu_items", [])
	for i in _hl.size():
		var tgt := 1.0 if i == int(_d.get("selected", 0)) else 0.0
		_hl[i] = lerpf(_hl[i], tgt, 1.0 - exp(-delta * 14.0))
	_scroll = lerpf(_scroll, _scroll_target, 1.0 - exp(-delta * 12.0))
	if items.size() == 0:
		_scroll = 0.0
	if _c:
		_c.queue_redraw()


# ---------------------------------------------------------------- drawing helpers

func _col(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * clampf(a, 0.0, 1.0))


func _ease(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


func _fs(base: float) -> int:
	return maxi(8, roundi(base * _u))


func _tw(font: Font, text: String, size: int, track: float) -> float:
	if track <= 0.001 or text.is_empty():
		return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var w := 0.0
	for i in text.length():
		w += font.get_char_size(text.unicode_at(i), size).x + track * size
	return w - track * size


## Draws text with pos.y = top of line. align: 0 left, 1 centre, 2 right. Returns width.
func _txt(font: Font, text: String, pos: Vector2, size: int, col: Color, track := 0.0, align := 0) -> float:
	if text.is_empty() or col.a < 0.01:
		return 0.0
	var w := _tw(font, text, size, track)
	var x := pos.x
	if align == 1:
		x -= w * 0.5
	elif align == 2:
		x -= w
	var base := Vector2(roundf(x), roundf(pos.y + font.get_ascent(size)))
	if track <= 0.001:
		_c.draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	else:
		for i in text.length():
			_c.draw_char(font, base, text[i], size, col)
			base.x += font.get_char_size(text.unicode_at(i), size).x + track * size
	return w


func _micro(text: String, pos: Vector2, base: float, col: Color, track := 0.14, align := 0) -> float:
	return _txt(_mono, text, pos, _fs(base), col, track, align)


func _stroke_width(text: String, h: float, track: float) -> float:
	var s := h / 6.0
	var w := 0.0
	for i in text.length():
		var g = _glyphs.get(text[i].to_upper())
		w += (3.0 if g == null else float(g["w"])) + track
	return maxf(0.0, (w - track) * s)


func _stroke_text(text: String, pos: Vector2, h: float, track: float, col: Color, lw: float,
		align := 0, reveal := 1.0, glow := false) -> float:
	var s := h / 6.0
	var total := _stroke_width(text, h, track)
	var x := pos.x
	if align == 1:
		x -= total * 0.5
	elif align == 2:
		x -= total
	var n := text.length()
	for i in n:
		var g = _glyphs.get(text[i].to_upper())
		if g == null:
			x += (3.0 + track) * s
			continue
		var la := clampf(reveal * float(n + 3) - float(i), 0.0, 1.0)
		if la > 0.003:
			var cc := _col(col, la)
			for st in g["s"]:
				var pts := PackedVector2Array()
				for p in st:
					pts.append(Vector2(x + p.x * s, pos.y + p.y * s))
				if glow:
					_c.draw_polyline(pts, _col(col, 0.10 * la), lw * 2.3, true)
				_c.draw_polyline(pts, cc, lw, true)
		x += (float(g["w"]) + track) * s
	return total


func _line_fade(a: Vector2, b: Vector2, col: Color, w := 1.0, fade_end := true) -> void:
	var c0 := col
	var c1 := Color(col.r, col.g, col.b, 0.0)
	if not fade_end:
		var tmp := c0
		c0 = c1
		c1 = tmp
	_c.draw_polyline_colors(PackedVector2Array([a, b]), PackedColorArray([c0, c1]), w, true)


func _diamond(c: Vector2, r: float, col: Color, filled := true, lw := 1.0) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	if filled:
		_c.draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		_c.draw_polyline(pts, col, lw, true)


func _brackets(c: Vector2, half: float, ln: float, col: Color, lw: float) -> void:
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var k := c + Vector2(sx * half, sy * half)
			_c.draw_polyline(PackedVector2Array([k + Vector2(-sx * ln, 0), k, k + Vector2(0, -sy * ln)]), col, lw, true)


func _grad_left(a: float, frac: float) -> void:
	var gx := _w * frac
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(gx * 0.35, 0), Vector2(gx, 0),
		Vector2(gx, _h), Vector2(gx * 0.35, _h), Vector2(0, _h)])
	var cols := PackedColorArray([_col(INK, a), _col(INK, a * 0.78), _col(INK, 0.0),
		_col(INK, 0.0), _col(INK, a * 0.78), _col(INK, a)])
	_c.draw_polygon(pts, cols)


func _grad_v(y0: float, y1: float, a0: float, a1: float, col := INK) -> void:
	var pts := PackedVector2Array([Vector2(0, y0), Vector2(_w, y0), Vector2(_w, y1), Vector2(0, y1)])
	var cols := PackedColorArray([_col(col, a0), _col(col, a0), _col(col, a1), _col(col, a1)])
	_c.draw_polygon(pts, cols)


func _grad_h(x0: float, x1: float, a0: float, a1: float, col: Color) -> void:
	var pts := PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, _h), Vector2(x0, _h)])
	var cols := PackedColorArray([_col(col, a0), _col(col, a1), _col(col, a1), _col(col, a0)])
	_c.draw_polygon(pts, cols)


func _fmt_dist(d: float) -> String:
	return ("%.2f KM" % (d / 1000.0)) if d >= 1000.0 else ("%d M" % roundi(d))


func _fmt_time(t: float) -> String:
	var s := maxi(0, int(t))
	return "%02d:%02d" % [s / 60, s % 60]


## Angular key cap. Returns width. label "^" / "v" draw arrows.
func _keycap(pos: Vector2, label: String, h: float, col: Color, a: float, draw := true) -> float:
	var size := _fs(h * 0.5)
	var tw := _tw(_mono, label, size, 0.04) if label.length() > 1 or (label != "^" and label != "v") else 0.0
	var w := maxf(h, tw + h * 0.55)
	if not draw:
		return w
	var cut := h * 0.28
	var pts := PackedVector2Array([pos, pos + Vector2(w - cut, 0), pos + Vector2(w, cut), pos + Vector2(w, h),
		pos + Vector2(cut, h), pos + Vector2(0, h - cut), pos])
	_c.draw_polyline(pts, _col(col, 0.7 * a), maxf(1.0, _u), true)
	var mid := pos + Vector2(w * 0.5, h * 0.5)
	if label == "^" or label == "v":
		var d := -1.0 if label == "^" else 1.0
		_c.draw_colored_polygon(PackedVector2Array([mid + Vector2(0, d * h * 0.16), mid + Vector2(-h * 0.2, -d * h * 0.12),
			mid + Vector2(h * 0.2, -d * h * 0.12)]), _col(col, a))
	else:
		_txt(_mono, label, Vector2(mid.x, pos.y + (h - _mono.get_height(size)) * 0.5), size, _col(col, a), 0.04, 1)
	return w


func _hint_item(pos: Vector2, keys: Array, label: String, a: float, draw := true, scale := 1.0, tint := ICE) -> float:
	var h := 17.0 * _u * scale
	var x := pos.x
	for k in keys:
		x += _keycap(Vector2(x, pos.y), String(k), h, tint, a, draw) + 3.0 * _u
	x += 5.0 * _u
	var lw := _tw(_mono, label, _fs(9.5 * scale), 0.14)
	if draw:
		_micro(label, Vector2(x, pos.y + (h - _mono.get_height(_fs(9.5 * scale))) * 0.5), 9.5 * scale,
			_col(ICE if scale > 1.0 else DIM, a * 1.15), 0.14)
	return x + lw - pos.x


func _hint_row(center: Vector2, items: Array, a: float) -> void:
	var gap := 26.0 * _u
	var total := 0.0
	for it in items:
		total += _hint_item(Vector2.ZERO, it[0], it[1], a, false) + gap
	total -= gap
	var x := center.x - total * 0.5
	for it in items:
		x += _hint_item(Vector2(x, center.y), it[0], it[1], a) + gap


# ---------------------------------------------------------------- emblem / chrome

func _emblem(c: Vector2, r: float, prog: float, a: float) -> void:
	var lw := maxf(1.3, 1.7 * _u)
	var g0 := deg_to_rad(-70.0)
	var g1 := deg_to_rad(-30.0)
	var span := (TAU - (g1 - g0)) * prog
	if span > 0.01:
		_c.draw_arc(c, r, g1, g1 + span, 80, _col(ICE, 0.92 * a), lw, true)
		_c.draw_arc(c, r * 1.13, g1 + 0.35, g1 + 0.35 + span * 0.55, 60, _col(CYAN, 0.30 * a), lw * 0.6, true)
	for k in 3:
		var s0 := _t * 0.32 + k * TAU / 3.0
		_c.draw_arc(c, r * 0.80, s0, s0 + 0.85, 14, _col(CYAN, 0.55 * a * prog), lw * 0.7, true)
	for k in 4:
		var ang := k * PI * 0.5 + PI * 0.25 * 0.0
		var d := Vector2.from_angle(ang)
		_c.draw_line(c + d * r * 1.22, c + d * r * 1.36, _col(DIM, 0.8 * a * prog), lw * 0.7, true)
	var pv := clampf((prog - 0.25) / 0.75, 0.0, 1.0)
	var vp := PackedVector2Array([c + Vector2(-0.54, -0.42) * r, c + Vector2(0, 0.52) * r, c + Vector2(0.54, -0.42) * r])
	_c.draw_polyline(vp, _col(ICE, a * pv), lw * 1.5, true)
	var ip := PackedVector2Array([c + Vector2(-0.27, -0.40) * r, c + Vector2(0, 0.08) * r, c + Vector2(0.27, -0.40) * r])
	_c.draw_polyline(ip, _col(CORAL, 0.95 * a * pv), lw * 1.2, true)
	_c.draw_line(c + Vector2(0, -0.92) * r, c + Vector2(0, -0.58) * r, _col(CYAN, 0.55 * a * pv), lw * 0.7, true)
	_c.draw_line(c + Vector2(-0.18, 0.66) * r, c + Vector2(0.18, 0.66) * r, _col(CYAN, 0.45 * a * pv), lw * 0.7, true)
	_c.draw_line(c + Vector2(-0.08, 0.78) * r, c + Vector2(0.08, 0.78) * r, _col(CYAN, 0.30 * a * pv), lw * 0.7, true)
	# the vesper star sitting in the ring gap
	var sp := c + Vector2.from_angle(deg_to_rad(-50.0)) * r
	var pulse := 1.0 + 0.18 * sin(_t * 2.2)
	var sa := a * clampf((prog - 0.6) / 0.4, 0.0, 1.0)
	_diamond(sp, r * 0.115 * pulse, _col(CORAL, sa))
	_c.draw_line(sp + Vector2(-r * 0.30, 0), sp + Vector2(r * 0.30, 0), _col(CORAL, 0.75 * sa), lw * 0.7, true)
	_c.draw_line(sp + Vector2(0, -r * 0.30), sp + Vector2(0, r * 0.30), _col(CORAL, 0.75 * sa), lw * 0.7, true)
	_c.draw_arc(sp, r * 0.2 * pulse, 0.0, TAU, 24, _col(CORAL, 0.35 * sa), lw * 0.6, true)


func _draw_chrome(a: float, left_label: String, right_label: String, ruler := true) -> void:
	var u := _u
	var m := 26.0 * u
	var cl := _col(CYAN, 0.42 * a)
	var corners := [[Vector2(m, m), 1.0, 1.0], [Vector2(_w - m, m), -1.0, 1.0],
		[Vector2(m, _h - m), 1.0, -1.0], [Vector2(_w - m, _h - m), -1.0, -1.0]]
	for cn in corners:
		var o: Vector2 = cn[0]
		var sx: float = cn[1]
		var sy: float = cn[2]
		_c.draw_polyline(PackedVector2Array([o + Vector2(sx * 16.0 * u, 0), o, o + Vector2(0, sy * 16.0 * u)]), cl, 1.0, true)
	_micro(left_label, Vector2(m + 24.0 * u, m - 1.0 * u), 9.0, _col(DIM, 0.85 * a), 0.22)
	_micro(right_label, Vector2(_w - m - 24.0 * u, m - 1.0 * u), 9.0, _col(DIM, 0.85 * a), 0.22, 2)
	if ruler:
		var y0 := m + 40.0 * u
		var y1 := _h - m - 40.0 * u
		var rx := m * 0.5
		_c.draw_line(Vector2(rx, y0), Vector2(rx, y1), _col(FAINT, 0.9 * a), 1.0, true)
		var step := 18.0 * u
		var n := int((y1 - y0) / step)
		for i in n + 1:
			var yy := y0 + i * step
			var ln := (8.0 if i % 5 == 0 else 4.0) * u
			_c.draw_line(Vector2(rx, yy), Vector2(rx + ln, yy), _col(FAINT, 1.2 * a), 1.0, true)
		var sy2 := y0 + fposmod(_t * 28.0 * u, y1 - y0)
		_c.draw_line(Vector2(rx - 2.0 * u, sy2), Vector2(rx + 12.0 * u, sy2), _col(CORAL, 0.8 * a), 1.2, true)


func _telemetry_right() -> String:
	return "RA %02d:%02d:%04.1f   DEC -31:07:%02d" % [14, 22 + int(_t / 60.0) % 30, fposmod(_t * 0.37, 60.0), 12 + int(_t * 0.2) % 40]


func _brand_small(x: float, y: float, a: float) -> void:
	var u := _u
	_emblem(Vector2(x + 17.0 * u, y + 17.0 * u), 15.0 * u, 1.0, a)
	_stroke_text("VESPERWAKE", Vector2(x + 46.0 * u, y + 9.0 * u), 15.0 * u, 1.6, _col(ICE, 0.95 * a), 1.3 * u)


func _nav_hints(x: float, y: float, a: float, ml: float) -> void:
	var note := String(_d.get("pad_note", ""))
	if _b("pad"):
		# Controller prompts are large and tinted so they read first when a pad is in use.
		var items := [[["LS", "D-PAD"], "SELECT", ICE], [["A"], "ACCEPT", TURQ], [["B"], "BACK", CORAL_HOT], [["START"], "PAUSE", ICE]]
		var yy := y - 7.0 * _u
		var xx := x
		for it in items:
			xx += _hint_item(Vector2(xx, yy), it[0], it[1], a, true, 1.5, it[2]) + 30.0 * _u
		_micro("KEYBOARD  ENTER  ESC    MOUSE  CLICK", Vector2(_w - ml, y + 3.0 * _u), 9.0, _col(DIM, 0.8 * a), 0.18, 2)
	else:
		var items := [[["^", "v"], "SELECT"], [["ENTER"], "ACCEPT"], [["ESC"], "BACK"]]
		var xx := x
		for it in items:
			xx += _hint_item(Vector2(xx, y), it[0], it[1], a) + 26.0 * _u
		_micro("MOUSE  CLICK    PAD  D-PAD  A  B", Vector2(_w - ml, y + 3.0 * _u), 9.0, _col(DIM, 0.8 * a), 0.18, 2)
	if not note.is_empty():
		_micro(note, Vector2(x, y - 26.0 * _u), 10.0, _col(CORAL_HOT, a * (0.7 + 0.3 * sin(_t * 6.0))), 0.28)


# ---------------------------------------------------------------- list widget

func _draw_list(x: float, top: float, bottom: float, row_w: float, a: float, compact: bool, gt: float,
		accent: Color) -> void:
	var u := _u
	var items: Array = _d.get("menu_items", [])
	var n := items.size()
	var sel := int(_d.get("selected", 0))
	var rebinding := _b("rebinding")
	_rects.resize(n)
	for i in n:
		_rects[i] = Rect2()
	var rowh := (30.0 if compact else 42.0) * u
	var cap := maxi(1, int(floor((bottom - top) / rowh)))
	var over := n > cap
	_scroll_target = clampf(float(sel) - float(cap - 1) * 0.5, 0.0, float(n - cap)) if over else 0.0
	for i in n:
		var y := top + (float(i) - _scroll) * rowh
		if y < top - rowh * 0.55 or y > bottom - rowh * 0.45:
			continue
		var ef := 1.0
		if over:
			ef = clampf((y - top + rowh * 0.55) / (rowh * 0.8), 0.0, 1.0) * clampf((bottom - y - rowh * 0.45) / (rowh * 0.8), 0.0, 1.0)
		var st := clampf((gt - (0.9 if not compact else 0.1) - float(mini(i, 8)) * (0.08 if not compact else 0.03)) / 0.4, 0.0, 1.0)
		var ia := a * ef * _ease(st)
		if ia < 0.01:
			continue
		if ef > 0.45:
			_rects[i] = Rect2(x - 16.0 * u, y, row_w + 32.0 * u, rowh)
		var raw := String(items[i])
		var label := raw
		var value := ""
		var tab := raw.find("\t")
		if tab >= 0:
			label = raw.substr(0, tab)
			value = raw.substr(tab + 1)
		label = label.to_upper()
		value = value.to_upper()
		var h: float = _hl[i] if i < _hl.size() else 0.0
		var yc := y + rowh * 0.5
		if label.begins_with("#"):
			label = label.substr(1).strip_edges()
			_micro(label, Vector2(x, yc - 4.0 * u), 9.5, _col(accent, 0.9 * ia), 0.3)
			var lw0 := _tw(_mono, label, _fs(9.5), 0.3)
			_line_fade(Vector2(x + lw0 + 12.0 * u, yc), Vector2(x + row_w, yc), _col(accent, 0.45 * ia), 1.0)
			continue
		var base := DIM.lerp(ICE, h)
		if compact:
			if h > 0.01:
				_c.draw_rect(Rect2(x - 8.0 * u, y + 2.0 * u, row_w + 16.0 * u, rowh - 4.0 * u), _col(CYAN, 0.07 * h * ia))
				_c.draw_colored_polygon(PackedVector2Array([Vector2(x - 6.0 * u, yc - 4.0 * u), Vector2(x - 6.0 * u, yc + 4.0 * u),
					Vector2(x + 1.0 * u, yc)]), _col(accent, ia * h))
				_c.draw_line(Vector2(x - 8.0 * u, y + 2.0 * u), Vector2(x - 8.0 * u, y + rowh - 2.0 * u), _col(accent, ia * h), 1.5 * u, true)
			_c.draw_line(Vector2(x, y + rowh - 1.0), Vector2(x + row_w, y + rowh - 1.0), _col(FAINT, 0.7 * ia), 1.0, true)
			var fsz := _fs(11.5)
			_txt(_mono, label, Vector2(x + 12.0 * u, yc - _mono.get_height(fsz) * 0.5), fsz, _col(base, ia), 0.1)
			if i == sel and rebinding:
				var bl := 0.55 + 0.45 * sin(_t * 7.0)
				_txt(_mono, "[ PRESS KEY / BUTTON ]", Vector2(x + row_w - 6.0 * u, yc - _mono.get_height(fsz) * 0.5), fsz,
					_col(CORAL_HOT, ia * bl), 0.1, 2)
			elif not value.is_empty():
				var vc := CYAN.lerp(ICE, h)
				_txt(_mono, value, Vector2(x + row_w - 6.0 * u, yc - _mono.get_height(fsz) * 0.5), fsz, _col(vc, ia * (0.75 + 0.25 * h)), 0.1, 2)
		else:
			var lx := x + 62.0 * u + 12.0 * u * _ease(h)
			var lh := 15.0 * u
			_diamond(Vector2(x + 5.0 * u, yc), (3.0 + 1.5 * h) * u, _col(accent if h > 0.5 else DIM, ia * (0.4 + 0.6 * h)), h > 0.5, 1.0)
			_micro("%02d" % (i + 1), Vector2(x + 22.0 * u, yc - _mono.get_height(_fs(9.5)) * 0.5), 9.5, _col(DIM, ia * (0.6 + 0.4 * h)), 0.1)
			_stroke_text(label, Vector2(lx, yc - lh * 0.5), lh, 1.5, _col(base, ia), (1.4 + 0.5 * h) * u, 0, 1.0, h > 0.6)
			if h > 0.01:
				_line_fade(Vector2(x, y + rowh - 3.0 * u), Vector2(x + row_w, y + rowh - 3.0 * u), _col(accent, 0.75 * h * ia), 1.2)
				_c.draw_line(Vector2(x, y + rowh - 3.0 * u), Vector2(x + 28.0 * u * h, y + rowh - 3.0 * u), _col(accent, ia * h), 2.0 * u, true)
			if not value.is_empty():
				_micro(value, Vector2(x + row_w, yc - _mono.get_height(_fs(10)) * 0.5), 10, _col(CYAN, ia * (0.6 + 0.4 * h)), 0.14, 2)
	if over:
		var tx := x + row_w + 24.0 * u
		_c.draw_line(Vector2(tx, top), Vector2(tx, bottom), _col(FAINT, a), 1.0, true)
		var span := bottom - top
		var tl := span * float(cap) / float(n)
		var ty := top + (span - tl) * (_scroll / float(n - cap))
		_c.draw_line(Vector2(tx, ty), Vector2(tx, ty + tl), _col(accent, 0.9 * a), 2.0 * u, true)
		_micro("%02d / %02d" % [sel + 1, n], Vector2(x + row_w, bottom + 6.0 * u), 9.0, _col(DIM, a), 0.2, 2)


# ---------------------------------------------------------------- screens

func _draw_title(a: float) -> void:
	var u := _u
	var t: float = _gt["title"]
	var ml := maxf(72.0 * u, _w * 0.07)
	var oy := maxf(0.0, (_h - 720.0 * u) * 0.5)
	_grad_left(0.80 * a, 0.64)
	_grad_v(_h - 150.0 * u, _h, 0.0, 0.55 * a)
	_grad_v(0.0, 110.0 * u, 0.45 * a, 0.0)
	_draw_chrome(a, "ANGELUS REACH  //  SYS 0417", _telemetry_right())
	var r := 40.0 * u
	var prog := _ease(clampf((t - 0.15) / 1.5, 0.0, 1.0))
	_emblem(Vector2(ml + r, oy + 112.0 * u), r, prog, a)
	var ly := oy + 190.0 * u
	var lh := 48.0 * u
	var track := 1.9
	var rev := clampf((t - 0.55) / 1.5, 0.0, 1.0)
	var tw := _stroke_text("VESPERWAKE", Vector2(ml, ly), lh, track, _col(ICE, a), 2.1 * u, 0, rev, true)
	var uy := ly + lh + 16.0 * u
	var lr := _ease(clampf((t - 1.4) / 0.9, 0.0, 1.0))
	var xw := ml + _stroke_width("VESPER", lh, track) + track * lh / 6.0
	_c.draw_line(Vector2(ml, uy), Vector2(xw - 8.0 * u, uy), _col(CYAN, 0.55 * a * lr), 1.0, true)
	_c.draw_line(Vector2(xw, uy), Vector2(xw + (ml + tw - xw) * lr, uy), _col(CORAL, a), 2.0 * u, true)
	_c.draw_line(Vector2(ml, uy - 4.0 * u), Vector2(ml, uy + 4.0 * u), _col(CYAN, 0.8 * a * lr), 1.0, true)
	var sa := _ease(clampf((t - 1.7) / 0.8, 0.0, 1.0)) * a
	_micro("EXPERIMENTAL FIGHTER PROGRAM", Vector2(ml, uy + 14.0 * u), 10.0, _col(ICE, 0.75 * sa), 0.34)
	_micro(_s("location", "ANGELUS REACH") + "  //  " + _s("mission", "FIRST LIGHT"), Vector2(ml, uy + 32.0 * u), 10.0,
		_col(CORAL_HOT, 0.85 * sa), 0.34)
	_draw_list(ml, oy + 372.0 * u, _h - 100.0 * u, 360.0 * u, a, false, t, CORAL)
	var ha := _ease(clampf((t - 2.0) / 0.8, 0.0, 1.0)) * a
	_nav_hints(ml, _h - 26.0 * u - 34.0 * u, ha, ml)


func _draw_options(a: float) -> void:
	var u := _u
	var t: float = _gt["opts"]
	var ml := maxf(72.0 * u, _w * 0.07)
	var oy := maxf(0.0, (_h - 720.0 * u) * 0.4)
	_grad_left(0.90 * a, 0.72)
	_grad_v(_h - 130.0 * u, _h, 0.0, 0.5 * a)
	_draw_chrome(a, "SYSTEMS  //  CONFIGURATION", _telemetry_right())
	_brand_small(ml, oy + 44.0 * u, a)
	var ha := _ease(clampf(t / 0.5, 0.0, 1.0))
	_stroke_text("SETTINGS", Vector2(ml, oy + 112.0 * u), 30.0 * u, 1.6, _col(ICE, a * ha), 2.0 * u)
	var row_w := minf(620.0 * u, _w * 0.5)
	_line_fade(Vector2(ml, oy + 162.0 * u), Vector2(ml + row_w, oy + 162.0 * u), _col(CYAN, 0.6 * a), 1.0)
	_c.draw_line(Vector2(ml, oy + 162.0 * u), Vector2(ml + 40.0 * u, oy + 162.0 * u), _col(CORAL, a), 2.0 * u, true)
	if _b("rebinding"):
		var bl := 0.6 + 0.4 * sin(_t * 7.0)
		_micro("AWAITING INPUT  //  PRESS ANY KEY OR BUTTON  //  " + ("START CANCELS" if _b("pad") else "ESC CANCELS"), Vector2(ml, oy + 172.0 * u), 9.5,
			_col(CORAL_HOT, a * bl), 0.18)
	else:
		_micro("SELECT A ROW  //  " + ("A TO CHANGE  //  B BACK" if _b("pad") else "ENTER TO CHANGE"), Vector2(ml, oy + 172.0 * u), 9.5, _col(DIM, a), 0.18)
	_draw_list(ml, oy + 214.0 * u, _h - 96.0 * u, row_w, a, true, t, CORAL)
	_nav_hints(ml, _h - 26.0 * u - 34.0 * u, a, ml)


func _controls_card(x: float, y: float, w: float, a: float) -> void:
	var u := _u
	var entries := [
		[["W", "A", "S", "D"], "THRUST / STRAFE"], [["SPACE", "C"], "CLIMB / DESCEND"], [["Q", "E"], "ROLL"],
		[["MOUSE"], "AIM  (OR ARROWS)"], [["LMB"], "FIRE"], [["RMB"], "BOOST"],
		[["SHIFT"], "DODGE"], [["F"], "TOGGLE DRIFT"], [["V"], "CAMERA"],
		[["R"], "CYCLE POWER"], [["TAB"], "LOCK TARGET"], [["ESC"], "PAUSE / BACK"],
	]
	if _b("pad"):
		var pk: Array = _d.get("pad_keys", [])
		if not pk.is_empty():
			entries = pk
	_micro("FLIGHT CONTROLS" + ("  //  CONTROLLER" if _b("pad") else ""), Vector2(x, y - 22.0 * u), 9.5, _col(CORAL_HOT, 0.9 * a), 0.3)
	_line_fade(Vector2(x + (250.0 if _b("pad") else 140.0) * u, y - 17.0 * u), Vector2(x + w, y - 17.0 * u), _col(CYAN, 0.35 * a), 1.0)
	var cw := w / 3.0
	for i in entries.size():
		var cx := x + (i % 3) * cw
		var cy := y + (i / 3) * 27.0 * u
		var keys: Array = entries[i][0]
		var kx := cx
		for k in keys:
			kx += _keycap(Vector2(kx, cy), String(k), 18.0 * u, ICE, a) + 3.0 * u
		_micro(String(entries[i][1]), Vector2(cx + 128.0 * u, cy + 4.0 * u), 9.5, _col(DIM, 1.1 * a), 0.14)


func _draw_pause(a: float) -> void:
	var u := _u
	var t: float = _gt["pause"]
	var ml := maxf(72.0 * u, _w * 0.07)
	var oy := maxf(0.0, (_h - 720.0 * u) * 0.3)
	_c.draw_rect(Rect2(0, 0, _w, _h), _col(INK, 0.40 * a))
	_grad_left(0.78 * a, 0.62)
	_grad_v(_h - 150.0 * u, _h, 0.0, 0.5 * a)
	_draw_chrome(a, "SUSPENDED  //  " + _s("location", "ANGELUS REACH"), _telemetry_right(), false)
	_brand_small(ml, oy + 44.0 * u, a)
	var ha := _ease(clampf(t / 0.4, 0.0, 1.0))
	_stroke_text("PAUSED", Vector2(ml, oy + 112.0 * u), 34.0 * u, 2.0, _col(ICE, a * ha), 2.2 * u, 0, 1.0, true)
	var row_w := 360.0 * u
	_line_fade(Vector2(ml, oy + 166.0 * u), Vector2(ml + row_w + 120.0 * u, oy + 166.0 * u), _col(CYAN, 0.6 * a), 1.0)
	_c.draw_line(Vector2(ml, oy + 166.0 * u), Vector2(ml + 40.0 * u, oy + 166.0 * u), _col(CORAL, a), 2.0 * u, true)
	var st := "MISSION  %s   //   HULL %d%%   //   HOSTILES %d/%d   //   T+ %s" % [
		_s("mission", "FIRST LIGHT"), roundi(_f("hull", 1.0) * 100.0), int(_d.get("kills", 0)), int(_d.get("total", 0)), _fmt_time(_f("mission_time"))]
	_micro(st, Vector2(ml, oy + 178.0 * u), 9.5, _col(DIM, 1.1 * a), 0.16)
	var card_h := (5.0 if _b("pad") else 4.0) * 27.0 * u
	var card_y := _h - 76.0 * u - card_h
	_draw_list(ml, oy + 212.0 * u, maxf(oy + 212.0 * u + 42.0 * u, card_y - 36.0 * u), row_w, a, false, t, CORAL)
	_controls_card(ml, card_y, minf(_w - ml * 2.0, 1020.0 * u), a * _ease(clampf((t - 0.3) / 0.5, 0.0, 1.0)))
	_nav_hints(ml, _h - 26.0 * u - 34.0 * u + 20.0 * u, a, ml)


func _draw_end(a: float) -> void:
	var u := _u
	var t: float = _gt["end"]
	var win := _mode == "victory"
	var acc := TURQ if win else CORAL
	var ml := maxf(72.0 * u, _w * 0.07)
	var oy := maxf(0.0, (_h - 720.0 * u) * 0.5)
	_c.draw_rect(Rect2(0, 0, _w, _h), _col(INK, (0.18 if win else 0.38) * a))
	_grad_left(0.88 * a, 0.68)
	_grad_v(_h - 150.0 * u, _h, 0.0, 0.5 * a)
	if not win and _b("flashes", true):
		var pl := 0.5 + 0.5 * sin(_t * 2.4)
		_edge_glow(CORAL, 140.0 * u, (0.10 + 0.10 * pl) * a)
	_draw_chrome(a, "%s  //  %s" % [_s("location", "ANGELUS REACH"), "TRANSMISSION CLEAR" if win else "SIGNAL LOST"], _telemetry_right())
	_brand_small(ml, oy + 44.0 * u, a)
	var ia := _ease(clampf(t / 0.8, 0.0, 1.0))
	_micro("MISSION 01  //  " + _s("mission", "FIRST LIGHT"), Vector2(ml, oy + 126.0 * u), 10.0, _col(acc, 0.95 * a * ia), 0.34)
	var title := "MISSION COMPLETE" if win else "SIGNAL LOST"
	_stroke_text(title, Vector2(ml, oy + 152.0 * u), 42.0 * u, 1.8, _col(ICE if win else CORAL_HOT, a), 2.2 * u, 0,
		clampf((t - 0.15) / 1.3, 0.0, 1.0), true)
	var sub := ("%s IS CLEAR. THE WAKE HOLDS." % _s("location", "ANGELUS REACH")) if win else "FIGHTER LOST. THE SQUADRON WAITS FOR YOUR RETURN."
	_micro(sub, Vector2(ml, oy + 214.0 * u), 10.5, _col(DIM, 1.2 * a * ia), 0.22)
	_line_fade(Vector2(ml, oy + 238.0 * u), Vector2(ml + 520.0 * u, oy + 238.0 * u), _col(acc, 0.7 * a * ia), 1.0)
	var rows := [["HOSTILES DESTROYED", "%d / %d" % [int(_d.get("kills", 0)), int(_d.get("total", 0))]],
		["MISSION TIME", _fmt_time(_f("mission_time"))],
		["HULL INTEGRITY", "%d%%" % roundi(_f("hull", 0.0) * 100.0)]]
	for i in rows.size():
		var ra := a * _ease(clampf((t - 0.6 - i * 0.15) / 0.4, 0.0, 1.0))
		var ry := oy + 252.0 * u + i * 26.0 * u
		_micro(rows[i][0], Vector2(ml, ry), 10.0, _col(DIM, 1.1 * ra), 0.24)
		_micro(rows[i][1], Vector2(ml + 360.0 * u, ry), 10.5, _col(ICE, ra), 0.18, 2)
	_draw_list(ml, oy + 352.0 * u, _h - 100.0 * u, 360.0 * u, a, false, maxf(0.0, t - 0.5), acc)
	_nav_hints(ml, _h - 26.0 * u - 34.0 * u, a, ml)


func _edge_glow(col: Color, depth: float, alpha: float) -> void:
	if alpha <= 0.003:
		return
	var z := _col(col, 0.0)
	var c0 := _col(col, alpha)
	_c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(_w, 0), Vector2(_w, depth), Vector2(0, depth)]), PackedColorArray([c0, c0, z, z]))
	_c.draw_polygon(PackedVector2Array([Vector2(0, _h), Vector2(_w, _h), Vector2(_w, _h - depth), Vector2(0, _h - depth)]), PackedColorArray([c0, c0, z, z]))
	_c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(0, _h), Vector2(depth, _h), Vector2(depth, 0)]), PackedColorArray([c0, c0, z, z]))
	_c.draw_polygon(PackedVector2Array([Vector2(_w, 0), Vector2(_w, _h), Vector2(_w - depth, _h), Vector2(_w - depth, 0)]), PackedColorArray([c0, c0, z, z]))


# ---------------------------------------------------------------- flight HUD

func _seg_bar(pos: Vector2, w: float, h: float, v: float, ghost: float, col: Color, a: float, segs := 28) -> void:
	var gap := 2.0 * _u
	var sw := (w - gap * float(segs - 1)) / float(segs)
	for i in segs:
		var x := pos.x + float(i) * (sw + gap)
		var f := clampf(v * segs - i, 0.0, 1.0)
		var g := clampf(ghost * segs - i, 0.0, 1.0)
		_c.draw_rect(Rect2(x, pos.y, sw, h), _col(FAINT, 0.6 * a))
		if g > f:
			_c.draw_rect(Rect2(x, pos.y, sw * g, h), _col(CORAL_HOT, 0.55 * a))
		if f > 0.0:
			_c.draw_rect(Rect2(x, pos.y, sw * f, h), _col(col, a * (0.55 + 0.45 * f)))
	for q in 5:
		var tx := pos.x + w * q / 4.0
		_c.draw_line(Vector2(tx, pos.y - 3.0 * _u), Vector2(tx, pos.y - 1.0 * _u), _col(DIM, 0.7 * a), 1.0)


func _draw_hud(a: float) -> void:
	var u := _u
	var W := _w
	var H := _h
	var m := 26.0 * u
	var cen := Vector2(W * 0.5, H * 0.5)
	var flashes := _b("flashes", true)
	var combat := _phase == "combat" or _phase == "boss"
	var hull := _sv["hull"] as float
	# readability gradients and warning glow
	_grad_v(H - 190.0 * u, H, 0.0, 0.42 * a)
	_grad_v(0.0, 120.0 * u, 0.30 * a, 0.0)
	var low := clampf((0.35 - _f("hull", 1.0)) / 0.35, 0.0, 1.0)
	if low > 0.0:
		var pulse := (0.65 + 0.35 * sin(_t * 6.0)) if flashes else 0.8
		_edge_glow(CORAL, 150.0 * u, 0.32 * low * pulse * a)
	if _b("boss_exposed") and _phase == "boss":
		var ep := (0.6 + 0.4 * sin(_t * 5.0)) if flashes else 0.8
		_edge_glow(GOLD, 120.0 * u, 0.20 * ep * a)
	if _b("boosting") and _f("blur", 1.0) > 0.05:
		_draw_speedlines(cen, a * _f("blur", 1.0) * (1.0 if flashes else 0.5))
	_draw_evo_ring(_reticle_pos(), a, flashes)
	_draw_waypoint(a)
	_draw_targets(a)
	_draw_reticle(a, combat)
	_draw_strip(a, m)
	var full: bool = _mode in HUD_MODES
	if full:
		_draw_topleft(a, m, combat)
		_draw_topright(a, m)
	_draw_vitals(a, m)
	_draw_drive(a, m)
	if full:
		_draw_boss(m)
		_draw_message(a)
		_draw_warnings(a, flashes)
		_draw_hints(a, m)


func _reticle_pos() -> Vector2:
	var r := _v2("reticle")
	if r.x < 0.0 or r.y < 0.0:
		return Vector2(_w * 0.5, _h * 0.5)
	return r


func _draw_speedlines(cen: Vector2, a: float) -> void:
	var diag := Vector2(_w, _h).length() * 0.5
	for s in _streaks:
		var ph := fposmod(_t * (1.3 + s.z) + s.y, 1.0)
		var r0 := diag * (0.38 + 0.6 * ph)
		var ln := diag * 0.16 * ph * s.z
		var d := Vector2.from_angle(s.x)
		_c.draw_line(cen + d * r0, cen + d * (r0 + ln), _col(ICE, 0.22 * a * sin(ph * PI)), maxf(1.0, _u), true)


func _draw_evo_ring(p: Vector2, a: float, flashes: bool) -> void:
	if _evo_t > 1.8:
		return
	var k := _ease(_evo_t / 1.8)
	var al := (1.0 - k) * (0.7 if flashes else 0.3) * a
	_c.draw_arc(p, lerpf(20.0, 420.0, k) * _u, 0.0, TAU, 96, _col(CORAL_HOT, al), 2.0 * _u, true)
	_c.draw_arc(p, lerpf(10.0, 300.0, k) * _u, 0.0, TAU, 96, _col(TURQ, al * 0.7), 1.2 * _u, true)


func _draw_reticle(a: float, combat: bool) -> void:
	var u := _u
	var cen := Vector2(_w * 0.5, _h * 0.5)
	var p := _reticle_pos()
	var lk := _lock if combat else 0.0
	var col := ICE.lerp(CORAL_HOT, lk)
	var r := lerpf(15.0, 11.0, lk) * u
	var lw := maxf(1.3, 1.5 * u)
	var rot := _t * 0.6 * lk
	for k in 4:
		var c0 := k * PI * 0.5 + PI * 0.25 + rot
		_c.draw_arc(p, r, c0 - 0.5, c0 + 0.5, 12, _col(col, 0.95 * a), lw, true)
	for k in 4:
		var d := Vector2.from_angle(k * PI * 0.5 + rot)
		_c.draw_line(p + d * (r + 3.0 * u), p + d * (r + (9.0 + 5.0 * lk) * u), _col(col, 0.9 * a), lw, true)
	_c.draw_circle(p, 1.6 * u, _col(col, a))
	_c.draw_arc(p, r * 2.5, 0.0, TAU, 48, _col(CYAN, 0.12 * a), 1.0, true)
	if lk > 0.2:
		_diamond(p, 4.0 * u, _col(CORAL_HOT, 0.8 * a * lk), false, 1.0)
	# flight vector marker (where the ship is heading)
	var vm := _v2("vel_marker", cen)
	if vm.x < 0.0:
		vm = cen
	if vm.distance_to(p) > 10.0 * u:
		var vc := _col(CYAN, 0.55 * a)
		_c.draw_arc(vm, 5.0 * u, 0.0, TAU, 20, vc, 1.2, true)
		_c.draw_line(vm + Vector2(-13.0, 0) * u, vm + Vector2(-5.0, 0) * u, vc, 1.2, true)
		_c.draw_line(vm + Vector2(5.0, 0) * u, vm + Vector2(13.0, 0) * u, vc, 1.2, true)
		_c.draw_line(vm + Vector2(0, -13.0) * u, vm + Vector2(0, -5.0) * u, vc, 1.2, true)
	# lead indicator
	var ld := _v2("lead")
	if ld.x >= 0.0 and ld.y >= 0.0:
		var pulse := 1.0 + 0.08 * sin(_t * 9.0)
		var lc := _col(CORAL_HOT, 0.95 * a)
		if p.distance_to(ld) > 12.0 * u:
			_line_fade(p, ld, _col(CORAL, 0.28 * a), 1.0, false)
		_c.draw_arc(ld, 9.0 * u * pulse, 0.0, TAU, 28, lc, 1.6 * u, true)
		_c.draw_circle(ld, 1.5 * u, lc)
		for k in 4:
			var d := Vector2.from_angle(k * PI * 0.5 + PI * 0.25)
			_c.draw_line(ld + d * 12.0 * u, ld + d * 17.0 * u, lc, 1.4 * u, true)


func _draw_targets(a: float) -> void:
	var u := _u
	var cen := Vector2(_w * 0.5, _h * 0.5)
	var list: Array = _d.get("targets", [])
	var order: Array = []
	for tv in list:
		if tv is Dictionary:
			order.append(tv)
	# draw selected last so it sits on top
	order.sort_custom(func(x, y): return int(bool(x.get("selected", false))) < int(bool(y.get("selected", false))))
	for tv in order:
		var p: Vector2 = tv.get("pos", cen)
		var dist := float(tv.get("distance", 0.0))
		var hp := clampf(float(tv.get("hp", 1.0)), 0.0, 1.0)
		var boss := bool(tv.get("boss", false))
		var sel := bool(tv.get("selected", false))
		var on := bool(tv.get("on_screen", true))
		var col := CORAL_HOT if (sel or boss) else CORAL
		var open := boss and _b("boss_exposed")
		if open:
			col = GOLD
		if not on:
			_edge_marker(p, col, sel, boss, dist, a)
			continue
		var sz := clampf(remap(dist, 80.0, 2400.0, 52.0, 17.0), 15.0, 56.0) * u
		if boss:
			sz *= 1.7
		if sel:
			var lk := 1.0 + 0.7 * (1.0 - _ease(_lock))
			sz *= lk
			_brackets(p, sz, sz * 0.5, _col(col, a), 2.0 * u)
			_brackets(p, sz * 1.18, sz * 0.14, _col(col, 0.5 * a), 1.0)
			for k in 4:
				var d := Vector2.from_angle(k * PI * 0.5 + _t * 1.4)
				_diamond(p + d * (sz * 1.38), 2.2 * u, _col(col, 0.9 * a))
			var tx := p.x + sz * 1.45 + 8.0 * u
			_micro("TGT  " + _fmt_dist(dist), Vector2(tx, p.y - sz * 0.9), 10.0, _col(col, a), 0.12)
			_micro("INTEGRITY %d%%" % roundi(hp * 100.0), Vector2(tx, p.y - sz * 0.9 + 14.0 * u), 9.0, _col(ICE, 0.8 * a), 0.12)
			_line_fade(Vector2(p.x + sz * 1.2, p.y - sz * 0.9 + 6.0 * u), Vector2(tx - 3.0 * u, p.y - sz * 0.9 + 6.0 * u), _col(col, 0.6 * a), 1.0, false)
		else:
			var cc := _col(col, (0.95 if boss else 0.62) * a)
			_brackets(p, sz, sz * 0.32, cc, (1.8 if boss else 1.3) * u)
			if boss:
				_brackets(p, sz * 1.15, sz * 0.12, _col(col, 0.5 * a), 1.0)
		if open:
			var pr := 0.5 + 0.5 * sin(_t * 6.0)
			_c.draw_arc(p, sz * (1.5 + 0.18 * pr), 0.0, TAU, 48, _col(GOLD, (0.35 + 0.4 * pr) * a), 1.6 * u, true)
			_diamond(p, 3.0 * u, _col(GOLD, a))
		if boss:
			_micro("CORE OPEN" if open else "APEX", Vector2(p.x, p.y - sz * (1.35 if not sel else 1.6) - 12.0 * u), 9.5, _col(col, a), 0.4, 1)
		if hp < 0.999 or sel or boss:
			var bw := sz * 1.6
			var by := p.y + sz * (1.18 if sel else 1.0) + 7.0 * u
			_c.draw_rect(Rect2(p.x - bw * 0.5, by, bw, 3.0 * u), _col(FAINT, 0.9 * a))
			_c.draw_rect(Rect2(p.x - bw * 0.5, by, bw * hp, 3.0 * u), _col(col, 0.95 * a))


func _draw_waypoint(a: float) -> void:
	var wp = _d.get("waypoint", {})
	if not (wp is Dictionary) or (wp as Dictionary).is_empty() or _phase != "flight" or not (_mode in HUD_MODES):
		return
	var u := _u
	var p: Vector2 = wp.get("pos", Vector2(_w * 0.5, _h * 0.5))
	var dist := float(wp.get("distance", 0.0))
	var on := bool(wp.get("on_screen", true))
	var scan := clampf(float(wp.get("scan", 0.0)), 0.0, 1.0)
	var nm := String(wp.get("name", "BEACON")).to_upper()
	var guide := _b("guide")
	var cen := Vector2(_w * 0.5, _h * 0.5)
	var pulse := (0.5 + 0.5 * sin(_t * 4.5)) if guide else 0.0
	var al := minf(a * ((0.6 if on else 0.9) + 0.4 * pulse), a)
	var col := TURQ.lerp(ICE, 0.25 * pulse)
	var lab := nm + "  " + _fmt_dist(dist)
	if on:
		var sz := clampf(remap(dist, 150.0, 6000.0, 30.0, 12.0), 12.0, 30.0) * u
		_diamond(p, sz, _col(col, al), false, 1.4 * u)
		_diamond(p, sz * 0.4, _col(col, al * 0.8), false, 1.0)
		if guide:
			_c.draw_arc(p, sz * (1.5 + 0.35 * pulse), 0.0, TAU, 40, _col(col, 0.5 * a * (1.0 - pulse)), 1.2 * u, true)
		if scan > 0.0:
			_c.draw_arc(p, sz * 1.35, -PI * 0.5, -PI * 0.5 + TAU * scan, 48, _col(GOLD, a), 2.2 * u, true)
		_label_plate(Vector2(p.x, p.y + sz + 8.0 * u), lab, a)
		_micro(lab, Vector2(p.x, p.y + sz + 8.0 * u), 9.0, _col(col, a), 0.16, 1)
	else:
		var mm := 46.0 * u
		var q := Vector2(clampf(p.x, mm, _w - mm), clampf(p.y, mm + 24.0 * u, _h - mm - 40.0 * u))
		var dir := (p - cen).normalized() if p.distance_to(cen) > 1.0 else Vector2.UP
		var perp := Vector2(-dir.y, dir.x)
		var sz := 11.0 * u
		_diamond(q - dir * sz * 1.7, 3.0 * u, _col(col, al))
		_c.draw_polyline(PackedVector2Array([q - dir * sz * 0.6 + perp * sz, q + dir * sz * 0.6, q - dir * sz * 0.6 - perp * sz]),
			_col(col, al), 2.0 * u, true)
		var lp := q - dir * (sz * 3.0) - Vector2(dir.x * (96.0 * u if absf(dir.x) > 0.6 else 0.0), 5.0 * u)
		_label_plate(lp, lab, a)
		_micro(lab, lp, 9.0, _col(col, a), 0.12, 1)


func _label_plate(pos: Vector2, text: String, a: float) -> void:
	var tw := _tw(_mono, text, _fs(9.0), 0.14)
	_c.draw_rect(Rect2(pos.x - tw * 0.5 - 6.0 * _u, pos.y - 3.0 * _u, tw + 12.0 * _u, 17.0 * _u), _col(INK, 0.5 * a))


func _edge_marker(p: Vector2, col: Color, sel: bool, boss: bool, dist: float, a: float) -> void:
	var u := _u
	var cen := Vector2(_w * 0.5, _h * 0.5)
	var mm := 46.0 * u
	var q := Vector2(clampf(p.x, mm, _w - mm), clampf(p.y, mm + 24.0 * u, _h - mm - 40.0 * u))
	var dir := (p - cen).normalized() if p.distance_to(cen) > 1.0 else Vector2.UP
	var perp := Vector2(-dir.y, dir.x)
	var sz := (12.0 if sel else (10.0 if boss else 8.0)) * u
	var al := a * (1.0 if sel else 0.7)
	if sel:
		al *= 0.75 + 0.25 * sin(_t * 8.0)
	for k in 2:
		var o := -dir * (float(k) * sz * 0.8)
		_c.draw_polyline(PackedVector2Array([q + o - dir * sz * 0.6 + perp * sz, q + o + dir * sz * 0.5, q + o - dir * sz * 0.6 - perp * sz]),
			_col(col, al * (1.0 - 0.5 * k)), (2.0 if sel else 1.5) * u, true)
	_micro(_fmt_dist(dist), q - dir * (sz * 2.4) - Vector2(dir.x * 30.0 * u, 5.0 * u), 9.0, _col(col, al), 0.1, 1)


func _draw_strip(a: float, m: float) -> void:
	var u := _u
	var cx := _w * 0.5
	var sw := 170.0 * u
	var y := m + 6.0 * u
	var base := _col(DIM, 0.8 * a)
	_c.draw_line(Vector2(cx - sw, y + 12.0 * u), Vector2(cx + sw, y + 12.0 * u), _col(FAINT, 1.2 * a), 1.0, true)
	if _d.has("heading"):
		var hd := _f("heading")
		var sp := 17.0 * u
		var start := int(floor((hd - 50.0) / 5.0)) * 5
		for deg in range(start, start + 110, 5):
			var x := cx + (float(deg) - hd) / 5.0 * sp
			if absf(x - cx) > sw:
				continue
			var major := deg % 15 == 0
			var fade := 1.0 - pow(absf(x - cx) / sw, 3.0)
			_c.draw_line(Vector2(x, y + 12.0 * u), Vector2(x, y + (7.0 if major else 9.5) * u), _col(DIM, fade * a), 1.0)
			if deg % 30 == 0:
				var dd := posmod(deg, 360)
				var lab := {0: "N", 90: "E", 180: "S", 270: "W"}.get(dd, "%03d" % dd) as String
				_micro(lab, Vector2(x, y - 6.0 * u), 8.5, _col(ICE if lab.length() == 1 else DIM, fade * a), 0.1, 1)
		_micro("%03d" % posmod(roundi(hd), 360), Vector2(cx, y + 20.0 * u), 9.5, _col(ICE, a), 0.2, 1)
	else:
		var n := 16
		for i in n + 1:
			var x := cx - sw + sw * 2.0 * float(i) / float(n)
			var major := i % 4 == 0
			var fade := 1.0 - pow(absf(x - cx) / sw, 3.0)
			_c.draw_line(Vector2(x, y + 12.0 * u), Vector2(x, y + (7.0 if major else 9.5) * u), _col(DIM, fade * a), 1.0)
		_micro("BRG", Vector2(cx, y + 20.0 * u), 8.5, base, 0.3, 1)
	_c.draw_colored_polygon(PackedVector2Array([Vector2(cx, y + 13.0 * u), Vector2(cx - 4.0 * u, y + 6.0 * u), Vector2(cx + 4.0 * u, y + 6.0 * u)]), _col(ICE, a))
	var wpd = _d.get("waypoint", {})
	if wpd is Dictionary and not (wpd as Dictionary).is_empty() and _phase == "flight":
		var wpp: Vector2 = wpd.get("pos", Vector2(cx, 0))
		var wx := cx + clampf((wpp.x - cx) / maxf(cx, 1.0), -1.0, 1.0) * sw
		_diamond(Vector2(wx, y + 10.0 * u), 3.5 * u, _col(TURQ, a), true)
		_diamond(Vector2(wx, y + 10.0 * u), 6.0 * u, _col(TURQ, 0.6 * a), false, 1.0)
	for tv in _d.get("targets", []):
		if not (tv is Dictionary):
			continue
		var p: Vector2 = tv.get("pos", Vector2(cx, 0))
		var nx := clampf((p.x - cx) / maxf(cx, 1.0), -1.0, 1.0)
		var x := cx + nx * sw
		var on := bool(tv.get("on_screen", true))
		var sel := bool(tv.get("selected", false))
		var boss := bool(tv.get("boss", false))
		var col := CORAL_HOT if (sel or boss) else CORAL
		var s := (4.0 if (sel or boss) else 3.0) * u
		if on:
			_c.draw_colored_polygon(PackedVector2Array([Vector2(x, y + 11.0 * u), Vector2(x - s, y + 11.0 * u - s * 1.6), Vector2(x + s, y + 11.0 * u - s * 1.6)]),
				_col(col, 0.85 * a))
		else:
			var side := -1.0 if p.x < cx else 1.0
			if absf(p.x - cx) < 1.0:
				side = 0.0
			_c.draw_polyline(PackedVector2Array([Vector2(x - side * s, y + 6.0 * u), Vector2(x + side * s, y + 11.0 * u), Vector2(x - side * s, y + 16.0 * u)]),
				_col(col, 0.9 * a), 1.5 * u, true)


func _draw_topleft(a: float, m: float, combat: bool) -> void:
	var u := _u
	var x := m + 6.0 * u
	var y := m
	_diamond(Vector2(x + 3.0 * u, y + 6.0 * u), 3.5 * u, _col(CORAL, a))
	_micro(_s("mission", "FIRST LIGHT"), Vector2(x + 14.0 * u, y), 10.0, _col(ICE, a), 0.3)
	_micro(_s("location", "ANGELUS REACH"), Vector2(x + 14.0 * u, y + 15.0 * u), 8.5, _col(DIM, a), 0.3)
	_line_fade(Vector2(x, y + 33.0 * u), Vector2(x + 250.0 * u, y + 33.0 * u), _col(CYAN, 0.45 * a), 1.0)
	var obj := _s("objective")
	var ow := 310.0 * u
	var fs := _fs(13.0)
	var olines := 1
	if not obj.is_empty():
		var ou := obj.to_upper()
		olines = clampi(int(ceil(_tw(_sans, ou, fs, 0.0) / (ow * 0.92))), 1, 4)
		var bh := 20.0 * u + _sans.get_height(fs) * olines + 8.0 * u
		_c.draw_rect(Rect2(x - 10.0 * u, y + 38.0 * u, ow + 20.0 * u, bh), _col(INK, 0.38 * a))
		_c.draw_line(Vector2(x - 10.0 * u, y + 38.0 * u), Vector2(x - 10.0 * u, y + 38.0 * u + bh), _col(CORAL, 0.7 * a), 1.5 * u, true)
		_micro("OBJECTIVE", Vector2(x, y + 42.0 * u), 8.5, _col(CORAL_HOT, 0.9 * a), 0.3)
		_c.draw_multiline_string(_sans, Vector2(x, y + 56.0 * u + _sans.get_ascent(fs)), ou, HORIZONTAL_ALIGNMENT_LEFT,
			ow, fs, 4, _col(ICE, 0.98 * a))
	var yy := y + 56.0 * u + _sans.get_height(fs) * float(olines) + 22.0 * u
	var total := int(_d.get("total", 0))
	var kills := int(_d.get("kills", 0))
	if total > 0:
		_micro("HOSTILES", Vector2(x, yy), 8.5, _col(DIM, a), 0.3)
		_micro("%02d / %02d" % [kills, total], Vector2(x + 250.0 * u, yy), 9.5, _col(ICE, a), 0.2, 2)
		var pips := mini(total, 24)
		var pw := 250.0 * u / float(pips)
		for i in pips:
			var done := float(i) / float(pips) < float(kills) / float(total)
			var px := x + i * pw
			_c.draw_rect(Rect2(px, yy + 15.0 * u, pw - 2.0 * u, 4.0 * u), _col(CORAL if not done else FAINT, (0.85 if not done else 1.0) * a))
		yy += 32.0 * u
	if _phase == "flight":
		var pr := clampf(_f("progress"), 0.0, 1.0)
		_micro("ROUTE", Vector2(x, yy), 8.5, _col(DIM, a), 0.3)
		_micro("%d%%" % roundi(pr * 100.0), Vector2(x + 250.0 * u, yy), 9.5, _col(ICE, a), 0.2, 2)
		var ry := yy + 21.0 * u
		_c.draw_line(Vector2(x, ry), Vector2(x + 250.0 * u, ry), _col(FAINT, 1.3 * a), 1.0, true)
		_c.draw_line(Vector2(x, ry), Vector2(x + 250.0 * u * pr, ry), _col(TURQ, a), 2.0 * u, true)
		_diamond(Vector2(x, ry), 3.0 * u, _col(CYAN, a), false)
		_diamond(Vector2(x + 250.0 * u, ry), 3.0 * u, _col(CORAL, a), true)
		_diamond(Vector2(x + 250.0 * u * pr, ry), 3.5 * u, _col(ICE, a))


func _draw_topright(a: float, m: float) -> void:
	var u := _u
	var x := _w - m - 6.0 * u
	var y := m
	_micro("T+ " + _fmt_time(_f("mission_time")), Vector2(x, y), 10.0, _col(ICE, a), 0.3, 2)
	var cam := "COCKPIT" if _b("cockpit") else "CHASE"
	var cf := 1.0 if _cam_t > 1.6 else 1.0 + 0.8 * (1.0 - _cam_t / 1.6)
	_micro("CAM", Vector2(x - 150.0 * u, y + 17.0 * u), 8.5, _col(DIM, a), 0.3)
	_micro(cam, Vector2(x, y + 17.0 * u), 9.5, _col(ICE.lerp(Color.WHITE, minf(1.0, cf - 1.0)), a), 0.25, 2)
	var dr := _b("drift")
	var df := 1.0 if _drift_t > 1.6 else 1.0 + 0.8 * (1.0 - _drift_t / 1.6)
	_micro("FLIGHT", Vector2(x - 150.0 * u, y + 32.0 * u), 8.5, _col(DIM, a), 0.3)
	_micro("INERTIAL" if dr else "ASSISTED", Vector2(x, y + 32.0 * u), 9.5, _col((CORAL_HOT if dr else ICE).lerp(Color.WHITE, minf(1.0, df - 1.0)), a), 0.25, 2)
	var ev := _b("evolved")
	var ec := CORAL_HOT if ev else DIM
	var pulse := 0.8 + 0.2 * sin(_t * 3.0) if ev else 0.6
	_micro("SYMBIOTE", Vector2(x - 150.0 * u, y + 47.0 * u), 8.5, _col(DIM, a), 0.3)
	_micro("ACTIVE" if ev else "DORMANT", Vector2(x, y + 47.0 * u), 9.5, _col(ec, a * pulse), 0.25, 2)
	_line_fade(Vector2(x, y + 66.0 * u), Vector2(x - 190.0 * u, y + 66.0 * u), _col(CYAN, 0.4 * a), 1.0)
	if ev:
		for i in 3:
			_diamond(Vector2(x - 190.0 * u + i * 9.0 * u, y + 66.0 * u), 2.5 * u, _col(CORAL, a * (1.0 - i * 0.3)))


func _draw_vitals(a: float, m: float) -> void:
	var u := _u
	var x := m + 6.0 * u
	var bw := 230.0 * u
	var bh := 7.0 * u
	var rows := [["HULL", "hull"], ["SHLD", "shield"], ["ENRG", "energy"]]
	var y0 := _h - m - 3.0 * 26.0 * u
	_c.draw_rect(Rect2(x - 12.0 * u, y0 - 26.0 * u, 44.0 * u + bw + 64.0 * u, _h - m - y0 + 32.0 * u), _col(INK, 0.5 * a))
	_c.draw_line(Vector2(x - 6.0 * u, y0 - 6.0 * u), Vector2(x - 6.0 * u, _h - m), _col(CYAN, 0.4 * a), 1.0, true)
	for i in rows.size():
		var key: String = rows[i][1]
		var y := y0 + i * 26.0 * u + 6.0 * u
		var v: float = _sv[key]
		var col := ICE
		if key == "hull":
			col = CORAL.lerp(ICE, smoothstep(0.2, 0.55, v))
		elif key == "shield":
			col = TURQ
		else:
			col = GOLD.lerp(CYAN, 0.35)
		var live := _f(key, 1.0)
		var lc := DIM
		if key == "hull" and live < 0.3 or key == "shield" and live < 0.02:
			lc = CORAL_HOT
		_micro(String(rows[i][0]), Vector2(x, y - 2.0 * u), 9.0, _col(lc, a), 0.28)
		_seg_bar(Vector2(x + 44.0 * u, y), bw, bh, v, _gh[key], col, a)
		_micro("%3d" % roundi(live * 100.0), Vector2(x + 44.0 * u + bw + 10.0 * u, y - 2.0 * u), 9.0, _col(ICE, a), 0.12)
	var pw := _s("power", Power.label(Power.Mode.BALANCED))
	_micro("PWR " + pw, Vector2(x + 44.0 * u, y0 - 18.0 * u), 8.5, _col(DIM, a), 0.3)


func _draw_drive(a: float, m: float) -> void:
	var u := _u
	var xr := _w - m - 6.0 * u
	var yb := _h - m
	# power chips
	var chips := [Power.label(Power.Mode.ENGINES), Power.label(Power.Mode.SHIELDS), Power.label(Power.Mode.WEAPONS), Power.label(Power.Mode.BALANCED)]
	var cwd := 44.0 * u
	var chh := 18.0 * u
	var cur := _s("power", Power.label(Power.Mode.BALANCED))
	for i in 4:
		var cx := xr - float(4 - i) * (cwd + 4.0 * u) + 4.0 * u
		var cy := yb - chh
		var act: bool = chips[i] == cur
		var rect := Rect2(cx, cy, cwd, chh)
		if act:
			_c.draw_rect(rect, _col(CYAN, 0.16 * a))
			_c.draw_line(Vector2(cx, cy + chh), Vector2(cx + cwd, cy + chh), _col(CORAL, a), 2.0 * u, true)
		_c.draw_rect(rect, _col(ICE if act else FAINT, (0.7 if act else 1.0) * a), false, 1.0)
		_micro(chips[i], Vector2(cx + cwd * 0.5, cy + chh * 0.5 - _mono.get_height(_fs(9.0)) * 0.5), 9.0, _col(ICE if act else DIM, a), 0.2, 1)
	# speed readout
	var spd := _f("speed")
	var sy := yb - chh - 62.0 * u
	var boosting := _b("boosting")
	var sc := CORAL_HOT if boosting else ICE
	_stroke_text("%d" % roundi(spd), Vector2(xr - 44.0 * u, sy), 30.0 * u, 1.6, _col(sc, a), 2.0 * u, 2)
	_micro("M/S", Vector2(xr, sy + 20.0 * u), 9.0, _col(DIM, a), 0.3, 2)
	var by := sy + 40.0 * u
	var bw := 250.0 * u
	_c.draw_line(Vector2(xr - bw, by), Vector2(xr, by), _col(FAINT, 1.3 * a), 1.0, true)
	var frac := clampf(spd / _smax, 0.0, 1.0)
	for i in 21:
		var tx := xr - bw + bw * i / 20.0
		_c.draw_line(Vector2(tx, by), Vector2(tx, by - (4.0 if i % 5 == 0 else 2.0) * u), _col(DIM, a), 1.0)
	_c.draw_line(Vector2(xr - bw, by), Vector2(xr - bw + bw * frac, by), _col(sc, a), 2.5 * u, true)
	_diamond(Vector2(xr - bw + bw * frac, by), 3.0 * u, _col(sc, a))
	if boosting:
		_micro("BOOST", Vector2(xr - bw, by - 20.0 * u), 9.0, _col(CORAL_HOT, a * (0.7 + 0.3 * sin(_t * 12.0))), 0.35)
	# power triangle
	var tc := Vector2(xr - bw - 36.0 * u, yb - chh - 20.0 * u)
	var tr := 28.0 * u
	var v0 := tc + Vector2(0, -1.0) * tr
	var v1 := tc + Vector2(-0.87, 0.5) * tr
	var v2 := tc + Vector2(0.87, 0.5) * tr
	_c.draw_polyline(PackedVector2Array([v0, v1, v2, v0]), _col(FAINT, 1.5 * a), 1.0, true)
	_c.draw_polyline(PackedVector2Array([v0, v1, v2, v0]), _col(CYAN, 0.35 * a), 1.0, true)
	_micro("E", v0 + Vector2(0, -13.0 * u), 8.0, _col(DIM, a), 0.0, 1)
	_micro("S", v1 + Vector2(-10.0 * u, -2.0 * u), 8.0, _col(DIM, a), 0.0, 1)
	_micro("W", v2 + Vector2(10.0 * u, -2.0 * u), 8.0, _col(DIM, a), 0.0, 1)
	var dp := tc + _pw * tr * 0.8
	_c.draw_line(tc, dp, _col(CORAL, 0.6 * a), 1.0, true)
	_diamond(dp, 3.2 * u, _col(CORAL_HOT, a))


func _draw_boss(m: float) -> void:
	var a: float = _a["boss"] * _a["hud"]
	if a < 0.01:
		return
	var u := _u
	var cx := _w * 0.5
	var w := 430.0 * u
	var y := m + 56.0 * u
	var name := _s("boss_name", "APEX ORGANISM").to_upper()
	_micro(name, Vector2(cx, y - 15.0 * u), 9.5, _col(CORAL_HOT, a), 0.4, 1)
	_c.draw_polyline(PackedVector2Array([Vector2(cx - w * 0.5 - 8.0 * u, y - 2.0 * u), Vector2(cx - w * 0.5 - 14.0 * u, y + 4.0 * u),
		Vector2(cx - w * 0.5 - 14.0 * u, y + 14.0 * u)]), _col(CORAL, 0.8 * a), 1.0, true)
	_c.draw_polyline(PackedVector2Array([Vector2(cx + w * 0.5 + 8.0 * u, y - 2.0 * u), Vector2(cx + w * 0.5 + 14.0 * u, y + 4.0 * u),
		Vector2(cx + w * 0.5 + 14.0 * u, y + 14.0 * u)]), _col(CORAL, 0.8 * a), 1.0, true)
	var open := _b("boss_exposed")
	_seg_bar(Vector2(cx - w * 0.5, y + 4.0 * u), w, 8.0 * u, _sv["boss_hp"], _gh["boss_hp"], GOLD if open else CORAL, a, 60)
	if open:
		var op := (0.65 + 0.35 * sin(_t * 8.0)) if _b("flashes", true) else 0.95
		_c.draw_rect(Rect2(cx - 120.0 * u, y + 30.0 * u, 240.0 * u, 20.0 * u), _col(INK, 0.5 * a))
		_micro("CORE EXPOSED  //  FIRE", Vector2(cx, y + 34.0 * u), 10.5, _col(GOLD, a * op), 0.4, 1)
	_micro("%d%%" % roundi(_f("boss_hp", 1.0) * 100.0), Vector2(cx, y + 18.0 * u), 8.5, _col(ICE, 0.85 * a), 0.2, 1)


func _draw_message(a: float) -> void:
	if _msg.is_empty():
		return
	var mt := _f("message_time")
	var out := 1.0
	if _msg_mt0 >= 1.0:
		out = clampf(mt / 0.7, 0.0, 1.0)
	else:
		out = 1.0 - clampf((_msg_age - 4.2) / 0.8, 0.0, 1.0)
	var ia := _ease(clampf(_msg_age / 0.35, 0.0, 1.0)) * out * a
	if ia < 0.01:
		return
	var u := _u
	var p := Vector2(_w * 0.5, _h * 0.855)
	var fs := _fs(15.0)
	var maxw := minf(_w * 0.46, _w - 2.0 * (90.0 + 22.0) * u - 48.0 * u)
	var lines: Array = []
	var cur := ""
	for word in _msg.to_upper().split(" ", false):
		var trial: String = word if cur.is_empty() else cur + " " + word
		if cur.is_empty() or _tw(_sans, trial, fs, 0.16) <= maxw:
			cur = trial
		else:
			lines.append(cur)
			cur = word
	lines.append(cur)
	if lines.size() > 4:
		lines.resize(4)
		lines[3] = String(lines[3]).left(maxi(0, String(lines[3]).length() - 3)) + "..."
	var lh := _sans.get_height(fs) * 1.25
	var tw := 0.0
	for ln in lines:
		tw = maxf(tw, _tw(_sans, String(ln), fs, 0.16))
	tw = minf(tw, maxw)
	var slide := (1.0 - _ease(clampf(_msg_age / 0.5, 0.0, 1.0))) * 14.0 * u
	var y0 := p.y - lh * float(lines.size()) * 0.5 + (lh - _sans.get_height(fs)) * 0.5
	var bgh := lh * float(lines.size()) + 24.0 * u
	_c.draw_rect(Rect2(p.x - tw * 0.5 - 18.0 * u, p.y - bgh * 0.5, tw + 36.0 * u, bgh), _col(INK, 0.45 * ia))
	for i in lines.size():
		_txt(_sans, String(lines[i]), Vector2(p.x, y0 + lh * i), fs, _col(ICE, ia), 0.16, 1)
	var gap := 22.0 * u
	var ext := 90.0 * u + slide * 4.0
	_line_fade(Vector2(p.x - tw * 0.5 - gap, p.y), Vector2(p.x - tw * 0.5 - gap - ext, p.y), _col(CYAN, 0.7 * ia), 1.0)
	_line_fade(Vector2(p.x + tw * 0.5 + gap, p.y), Vector2(p.x + tw * 0.5 + gap + ext, p.y), _col(CYAN, 0.7 * ia), 1.0)
	_diamond(Vector2(p.x - tw * 0.5 - gap + 6.0 * u, p.y), 2.5 * u, _col(CORAL, ia))
	_diamond(Vector2(p.x + tw * 0.5 + gap - 6.0 * u, p.y), 2.5 * u, _col(CORAL, ia))


func _draw_warnings(a: float, flashes: bool) -> void:
	var txt := _s("warning").to_upper()
	var hull := _f("hull", 1.0)
	if not txt.is_empty():
		pass
	elif hull < 0.25:
		txt = "HULL CRITICAL"
	elif _f("shield", 1.0) < 0.02 and (_phase == "combat" or _phase == "boss"):
		txt = "SHIELDS DOWN"
	if txt.is_empty():
		return
	var bl := (0.55 + 0.45 * sin(_t * 8.0)) if flashes else 0.9
	var p := Vector2(_w * 0.5, _h * 0.5 + 118.0 * _u)
	var th := (16.0 if not _s("warning").is_empty() else 13.0) * _u
	var tw := _stroke_width(txt, th, 1.8)
	var lim := _w * 0.7
	if tw > lim:
		th *= lim / tw
		tw = lim
	_c.draw_rect(Rect2(p.x - tw * 0.5 - 24.0 * _u, p.y - 8.0 * _u, tw + 48.0 * _u, th + 16.0 * _u), _col(INK, 0.45 * a))
	_stroke_text(txt, p, th, 1.8, _col(CORAL_HOT, a * bl), 1.5 * _u, 1)
	_diamond(p + Vector2(-tw * 0.5 - 16.0 * _u, th * 0.5), 3.5 * _u, _col(CORAL, a * bl))
	_diamond(p + Vector2(tw * 0.5 + 16.0 * _u, th * 0.5), 3.5 * _u, _col(CORAL, a * bl))


func _draw_hints(a: float, m: float) -> void:
	var u := _u
	var cx := _w * 0.5
	var y := _h - m - 20.0 * u
	var pages: Array = []
	match _phase:
		"flight":
			pages = [
				[[["W", "A", "S", "D"], "THRUST / STRAFE"], [["MOUSE"], "AIM"], [["SPACE", "C"], "CLIMB / DESCEND"]],
				[[["Q", "E"], "ROLL"], [["RMB"], "BOOST"], [["SHIFT"], "DODGE"]],
				[[["F"], "DRIFT"], [["V"], "CAMERA"], [["R"], "POWER"]],
			]
		"combat":
			pages = [
				[[["LMB"], "FIRE"], [["TAB"], "LOCK TARGET"], [["SHIFT"], "DODGE"]],
				[[["R"], "CYCLE POWER"], [["RMB"], "BOOST"], [["F"], "DRIFT"]],
			]
		"boss":
			pages = [
				[[["LMB"], "FIRE"], [["SHIFT"], "DODGE"], [["R"], "CYCLE POWER"]],
			]
	var dur := 6.5
	var total := dur * float(pages.size())
	var shown := false
	if _hint_t > 1.5 and _hint_t < total + 1.5 and _mode in HUD_MODES:
		var tt := _hint_t - 1.5
		var idx := mini(int(tt / dur), pages.size() - 1)
		var lt := tt - float(idx) * dur
		var ha := clampf(lt / 0.6, 0.0, 1.0) * clampf((dur - lt) / 0.6, 0.0, 1.0)
		if ha > 0.01:
			_hint_row(Vector2(cx, y - 8.0 * u), pages[idx], a * ha)
			shown = true
	if not shown:
		_micro("ESC  CONTROLS", Vector2(cx, y), 8.5, _col(DIM, 0.45 * a), 0.3, 1)


# ---------------------------------------------------------------- root draw

func _draw_all() -> void:
	_w = _c.size.x
	_h = _c.size.y
	_u = clampf(minf(_w / 1280.0, _h / 720.0), 0.7, 3.0)
	_rects.clear()
	if _a["hud"] > 0.004:
		_draw_hud(_a["hud"])
	if _a["title"] > 0.004:
		_draw_title(_a["title"])
	if _a["opts"] > 0.004:
		_draw_options(_a["opts"])
	if _a["pause"] > 0.004:
		_draw_pause(_a["pause"])
	if _a["end"] > 0.004:
		_draw_end(_a["end"])
