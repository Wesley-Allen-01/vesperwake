extends RefCounted
## VESPERWAKE ship shaders. Original code. One cached material per look; all
## per-ship variation goes through `instance uniform`s so repeated ships share
## materials and meshes (batch friendly on M2).

## What a cockpit screen shows. The values are the `screen_id` instance uniform; the screen shader
## reads them through %SCREEN_<ROLE>% placeholders filled from this enum, so adding a role here is
## the only place a role gets a number.
enum ScreenRole { RADAR, STATUS, COMMS }

static var _mats: Dictionary = {}
static var _shaders: Dictionary = {}

const NOISE := """
float h21(vec2 p) { vec2 q = fract(p * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), u.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), u.x), u.y);
}
// x = F1, y = F2, z = cell id
vec3 voro(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float d1 = 8.0; float d2 = 8.0; float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(h21(i + g), h21(i + g + 17.31));
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) { d2 = d1; d1 = d; id = h21(i + g + 5.17); }
			else if (d < d2) { d2 = d; }
		}
	}
	return vec3(sqrt(d1), sqrt(d2), id);
}
// Derivative bump mapping (no tangents needed). All inputs view space.
vec3 bump_n(vec3 n, vec3 dpdx, vec3 dpdy, float hx, float hy) {
	vec3 r1 = cross(dpdy, n); vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (hx * r1 + hy * r2);
	return normalize(abs(det) * n - grad + n * 1e-7);
}
"""

# ---------------------------------------------------------------- hull ----
const HULL := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 ceramic : source_color = vec3(0.88, 0.85, 0.78);
uniform vec3 titanium : source_color = vec3(0.045, 0.047, 0.055);
uniform vec3 livery : source_color = vec3(1.0, 0.36, 0.06);
uniform vec3 glow_color : source_color = vec3(0.3, 0.92, 1.0);
uniform vec3 vein_color : source_color = vec3(0.35, 1.0, 0.92);
uniform vec2 panel = vec2(1.4, 0.62);
uniform float pin_w = 1.0;
uniform float vein_gain = 1.0;
uniform float seam_w = 0.009;
uniform float seam_depth = 0.006;
uniform float coat = 0.7;
instance uniform float evolve = 0.0;
instance uniform float glow = 1.0;
%NOISE%
void fragment() {
	vec2 q = UV / panel;
	float row = floor(q.y);
	q.x += h21(vec2(row, 7.0)) * 0.6;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	vec2 d = min(f, 1.0 - f) * panel;
	float aa = max(fwidth(UV.x), fwidth(UV.y)) * 1.3;
	float seam = 1.0 - smoothstep(seam_w, seam_w + aa, min(d.x, d.y));
	float seam_fade = mix(1.0, 0.35, smoothstep(seam_w * 0.8, seam_w * 3.0, aa));
	float pr = h21(cell + row * 3.7);
	if (pr > 0.7) {
		float dd = abs(f.x - 0.5) * panel.x;
		seam = max(seam, 1.0 - smoothstep(seam_w * 0.7, seam_w * 0.7 + aa, dd));
	}
	// tiny fasteners in panel corners
	vec2 fc = (vec2(0.5) - abs(f - 0.5)) * panel;
	float fast = (1.0 - smoothstep(0.006, 0.006 + aa, length(fc - vec2(0.03)))) * step(0.45, pr);
	seam *= seam_fade;
	float grain = vnoise(UV * 90.0) * 0.5 + vnoise(UV * 23.0) * 0.5;

	// COLOR.a is a linear "livery coordinate": crisp double pinstripe on its 0.5 contour,
	// windowed by COLOR.r. COLOR.g titanium mask is sharpened to its 0.5 contour.
	float lc = COLOR.a;
	float lw = fwidth(lc) * 1.2;
	float pin = max(1.0 - smoothstep(0.022 * pin_w, 0.022 * pin_w + lw, abs(lc - 0.5)),
		1.0 - smoothstep(0.009 * pin_w, 0.009 * pin_w + lw, abs(lc - 0.5 - 0.085 * pin_w)));
	float liv = pin * step(0.01, lc) * smoothstep(0.3, 0.7, COLOR.r) * (1.0 - seam);
	float gw = max(fwidth(COLOR.g), 0.02);
	float tim = smoothstep(0.5 - gw, 0.5 + gw, COLOR.g);
	vec3 base = ceramic * (0.95 + 0.07 * pr) * (0.97 + 0.03 * grain);
	vec3 ti = titanium * (0.75 + 0.5 * grain);
	vec3 alb = mix(base, ti, tim);
	alb = mix(alb, livery, liv);
	alb *= 1.0 - seam * 0.6;
	alb *= 1.0 - fast * 0.5;

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 pearl = mix(vec3(0.72, 0.96, 1.0), vec3(0.86, 0.76, 1.0), 0.5 + 0.5 * sin(UV.x * 3.0 + fres * 6.0));
	alb = mix(alb, alb * pearl, evolve * 0.35 * (1.0 - tim));
	float flow = 0.5 + 0.5 * sin(UV.x * 2.5 - TIME * 3.0 + pr * 6.283);
	float vn = vnoise(UV * 4.0 + vec2(0.0, TIME * 0.03));
	float vl = 1.0 - smoothstep(0.0, 0.02 + fwidth(vn), abs(vn - 0.5));

	ALBEDO = alb;
	METALLIC = mix(0.0, 0.9, tim);
	ROUGHNESS = clamp(mix(0.3, 0.36, tim) + seam * 0.35 + (grain - 0.5) * 0.08 + pr * 0.05, 0.05, 1.0);
	SPECULAR = 0.5;
	CLEARCOAT = coat * (1.0 - tim) * (1.0 - seam);
	CLEARCOAT_ROUGHNESS = 0.12;
	EMISSION = glow_color * COLOR.b * glow * 4.0
		+ vein_color * evolve * (seam * (0.25 + 0.9 * flow) + vl * 0.6 * flow) * (0.4 + 0.6 * glow) * vein_gain;
	float h = -seam * seam_depth - fast * 0.002 + grain * 0.0004;
	NORMAL = bump_n(NORMAL, dFdx(VERTEX), dFdy(VERTEX), dFdx(h), dFdy(h));
}
"""

const CANOPY := """
shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;
uniform vec3 tint : source_color = vec3(0.95, 0.66, 0.26);
uniform vec3 frame_col : source_color = vec3(0.05, 0.05, 0.06);
instance uniform float evolve = 0.0;
void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float aa = fwidth(UV.x) * 1.5;
	float bands = abs(fract(UV.x / 0.62 + 0.5) - 0.5) * 0.62;
	float frame = 1.0 - smoothstep(0.022, 0.022 + aa, bands);
	vec3 R = reflect(-VIEW, NORMAL);
	float sky = smoothstep(-0.2, 0.7, R.y);
	ALBEDO = mix(tint * 0.6, frame_col, frame);
	METALLIC = mix(0.9, 0.8, frame);
	ROUGHNESS = mix(0.05, 0.35, frame);
	float inner = (1.0 - fres) * (1.0 - frame);
	EMISSION = vec3(0.2, 0.85, 1.0) * 0.06 * inner + tint * (fres * 0.18 + sky * 0.07) * (1.0 - frame)
		+ vec3(0.4, 1.0, 0.9) * evolve * frame * 1.5;
}
"""

const TURBINE := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform vec3 color : source_color = vec3(0.25, 0.88, 1.0);
uniform vec3 hot : source_color = vec3(0.9, 1.0, 1.0);
uniform vec3 evo_col : source_color = vec3(0.7, 0.45, 1.0);
instance uniform float glow = 1.0;
instance uniform float spin = 1.0;
instance uniform float evolve = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float blades = smoothstep(0.2, 0.85, 0.5 + 0.5 * sin(a * 17.0 + r * 5.0 - TIME * spin * 14.0));
	float hub = smoothstep(0.3, 0.2, r);
	float ring = smoothstep(0.1, 0.0, abs(r - 0.84));
	vec3 c = mix(color, evo_col, evolve);
	vec3 e = c * (0.3 + 0.9 * blades) * (1.0 - hub) + hot * hub * 1.3 + c * ring * 1.6;
	ALBEDO = e * glow * (0.8 + 1.4 * glow);
}
"""

const BEACON := """
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 color : source_color = vec3(1.0, 0.45, 0.1);
uniform float rate = 0.8;
void fragment() {
	float t = fract(TIME * rate);
	float blink = smoothstep(0.08, 0.0, t) + smoothstep(0.2, 0.14, abs(t - 0.2)) * 0.0;
	ALBEDO = color * (0.4 + 9.0 * blink);
}
"""

const PLUME := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 core : source_color = vec3(0.85, 1.0, 1.0);
uniform vec3 mid : source_color = vec3(0.1, 0.7, 1.0);
uniform vec3 tail : source_color = vec3(0.3, 0.15, 1.0);
uniform vec3 evo_tint : source_color = vec3(0.6, 0.3, 1.0);
uniform float intensity = 2.6;
uniform float diamond_freq = 30.0;
instance uniform float throttle = 0.5;
instance uniform float evolve = 0.0;
void fragment() {
	float u = clamp(UV.x, 0.0, 1.0);
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float body = facing * facing;
	float fall = pow(1.0 - u, 1.3 + (1.0 - throttle) * 2.5);
	float start = smoothstep(0.0, 0.05, u);
	float dm = mix(1.0, 0.72 + 0.28 * sin(u * diamond_freq - TIME * 40.0), (1.0 - u) * throttle);
	float flick = 0.92 + 0.08 * sin(TIME * 73.0 + UV.y * 3.0);
	vec3 c = mix(core, mid, smoothstep(0.0, 0.3, u));
	c = mix(c, tail, smoothstep(0.3, 1.0, u));
	c = mix(c, evo_tint * 1.2, evolve * smoothstep(0.1, 0.8, u));
	ALBEDO = c * body * fall * start * dm * flick * intensity * (0.35 + throttle);
}
"""

# ----------------------------------------------------------- biology -----
const BIO := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 shell : source_color = vec3(0.035, 0.04, 0.07);
uniform vec3 flesh : source_color = vec3(0.2, 0.055, 0.065);
uniform vec3 coral : source_color = vec3(1.0, 0.4, 0.13);
uniform vec3 deep : source_color = vec3(0.9, 0.1, 0.25);
uniform vec3 irid_a : source_color = vec3(0.1, 0.5, 0.6);
uniform vec3 irid_b : source_color = vec3(0.5, 0.15, 0.6);
uniform float pattern_scale = 1.0;
uniform float wave_amp = 0.16;
uniform float wave_k = 2.2;
uniform float wave_speed = 3.0;
uniform float glow_gain = 1.7;
instance uniform float glow = 1.0;
instance uniform float phase = 0.0;
%NOISE%
void vertex() {
	float w = COLOR.b;
	float ph = COLOR.a * 6.2831 + phase;
	VERTEX.y += sin(UV.x * wave_k - TIME * wave_speed + ph) * w * wave_amp;
	VERTEX.x += cos(UV.x * wave_k * 0.7 - TIME * wave_speed * 0.8 + ph * 1.3) * w * wave_amp * 0.6;
}
void fragment() {
	vec2 uv = UV * pattern_scale;
	float g = COLOR.g;
	float m = COLOR.r;
	float n1 = vnoise(uv * 3.0);
	float n2 = vnoise(uv * 11.0 + 3.1);
	vec3 v = voro(uv * 5.0);
	float cells = smoothstep(0.42, 0.15, v.x);
	float ridge = smoothstep(0.0, 0.12, v.y - v.x);
	float clouds = smoothstep(0.3, 0.95, 0.5 + 0.5 * sin(uv.x * 2.2 - TIME * 2.6 + phase + n1 * 4.0));
	float pulse = 0.75 + 0.25 * sin(TIME * 2.0 + phase);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 alb = mix(flesh * (0.7 + 0.6 * n2), shell * (0.8 + 0.5 * n1), g);
	alb += mix(irid_a, irid_b, clamp(fres + n1 * 0.4, 0.0, 1.0)) * fres * 0.35 * g;
	alb *= 0.75 + 0.25 * ridge;
	ALBEDO = alb;
	METALLIC = 0.3 * g;
	ROUGHNESS = clamp(mix(0.45, 0.2, g) + n2 * 0.1 + (1.0 - ridge) * 0.15, 0.05, 1.0);
	vec3 em = coral * m * (1.1 + 0.9 * pulse);
	em += mix(deep, coral, clouds) * cells * clouds * (0.2 + 0.8 * (1.0 - g)) * 0.9;
	em += coral * fres * 0.22 * g;
	EMISSION = em * glow * glow_gain;
	float h = (n2 * 0.01 + ridge * 0.006) * (0.4 + g);
	NORMAL = bump_n(NORMAL, dFdx(VERTEX), dFdy(VERTEX), dFdx(h), dFdy(h));
}
"""

const EVO_FIN := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 base_col : source_color = vec3(0.02, 0.05, 0.07);
uniform vec3 glow_a : source_color = vec3(0.3, 1.0, 0.95);
uniform vec3 glow_b : source_color = vec3(0.68, 0.36, 1.0);
instance uniform float unfold = 0.0;
instance uniform float glow = 1.0;
void fragment() {
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	float flow = 0.5 + 0.5 * sin(UV.x * 9.0 - TIME * 4.5);
	float rib = 1.0 - smoothstep(0.0, 0.015 + fwidth(UV.y), abs(fract(UV.y * 8.0) - 0.5) * 0.125);
	vec3 c = mix(glow_a, glow_b, clamp(UV.x * 0.4 + fres * 0.6, 0.0, 1.0));
	ALBEDO = base_col;
	METALLIC = 0.6;
	ROUGHNESS = 0.15;
	EMISSION = c * (COLOR.r * 1.4 + flow * 0.5 + rib * 0.4 + fres) * unfold * glow * 1.1;
}
"""

const CORE := """
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 c_deep : source_color = vec3(0.8, 0.07, 0.02);
uniform vec3 c_hot : source_color = vec3(1.0, 0.62, 0.22);
uniform vec3 c_white : source_color = vec3(1.0, 0.96, 0.86);
instance uniform float beat = 0.0;
instance uniform float glow = 1.0;
%NOISE%
void fragment() {
	float n = vnoise(UV * 4.0 + vec2(TIME * 0.3, -TIME * 0.2)) * 0.6 + vnoise(UV * 13.0 - vec2(0.0, TIME * 0.7)) * 0.4;
	vec3 v = voro(UV * 3.0 + vec2(0.0, TIME * 0.1));
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float t = clamp(n * 0.7 + facing * 0.5 + beat * 0.45 - v.x * 0.25, 0.0, 1.0);
	vec3 c = mix(c_deep, c_hot, smoothstep(0.2, 0.7, t));
	c = mix(c, c_white, smoothstep(0.78, 1.0, t));
	ALBEDO = c * (2.0 + beat * 6.0) * glow;
}
"""

const HALO := """
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 color : source_color = vec3(1.0, 0.42, 0.12);
instance uniform float beat = 0.0;
void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = color * pow(facing, 3.0) * (0.35 + beat * 1.4);
}
"""

const TRACERY := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 lead : source_color = vec3(0.025, 0.022, 0.03);
uniform vec3 glass_a : source_color = vec3(1.0, 0.36, 0.1);
uniform vec3 glass_b : source_color = vec3(0.85, 0.07, 0.32);
uniform vec3 glass_c : source_color = vec3(1.0, 0.78, 0.32);
uniform float cell_scale = 0.33;
instance uniform float unfold = 1.0;
instance uniform float beat = 0.0;
%NOISE%
void fragment() {
	vec3 v = voro(UV * cell_scale);
	float edge = v.y - v.x;
	float leadl = 1.0 - smoothstep(0.035, 0.07 + fwidth(edge), edge);
	vec3 glass = mix(glass_a, glass_b, v.z);
	glass = mix(glass, glass_c, step(0.82, v.z));
	float frame = COLOR.g;
	float shim = 0.8 + 0.2 * sin(TIME * 1.3 + v.z * 6.283);
	float lit = (1.0 - leadl) * (1.0 - frame) * (0.25 + 0.75 * unfold) * (0.7 + 0.6 * beat) * shim;
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = mix(lead, glass * 0.25, (1.0 - leadl) * (1.0 - frame));
	METALLIC = 0.4 * max(leadl, frame);
	ROUGHNESS = mix(0.2, 0.4, frame);
	EMISSION = glass * lit * 1.6 + glass_a * fres * 0.25 * unfold + glass_a * COLOR.r * 1.5 * (0.5 + beat);
}
"""

# ------------------------------------------------------------ cockpit ----
const SCREEN := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform vec3 ink : source_color = vec3(0.35, 0.95, 1.0);
uniform vec3 warm : source_color = vec3(1.0, 0.55, 0.15);
uniform vec3 evo_ink : source_color = vec3(0.7, 0.5, 1.0);
instance uniform float screen_id = 0.0;
instance uniform float throttle = 0.5;
instance uniform float evolve = 0.0;
instance uniform float power = 1.0;
%NOISE%
bool is_role(float id, float role) { return abs(id - role) < 0.5; }
float line_at(float v, float c, float w, float px) { return 1.0 - smoothstep(w, w + px, abs(v - c)); }
void fragment() {
	vec2 uv = UV;
	float px = max(fwidth(uv.x), fwidth(uv.y)) * 1.5;
	vec2 p = (uv - 0.5) * vec2(1.6, 1.0);
	vec3 c = vec3(0.004, 0.012, 0.016);
	vec3 k = mix(ink, evo_ink, evolve * (0.5 + 0.5 * sin(TIME * 2.0 + uv.x * 6.0)));
	float border = max(line_at(uv.x, 0.03, 0.004, px), line_at(uv.x, 0.97, 0.004, px));
	border = max(border, max(line_at(uv.y, 0.05, 0.006, px), line_at(uv.y, 0.95, 0.006, px)));
	c += k * border * 0.5;
	if (is_role(screen_id, %SCREEN_RADAR%)) {
		float r = length(p);
		float a = atan(p.y, p.x);
		float rings = max(line_at(r, 0.15, 0.004, px), max(line_at(r, 0.3, 0.004, px), line_at(r, 0.45, 0.004, px)));
		float sweep_a = mod(a - TIME * 2.0, 6.2831);
		float sweep = exp(-sweep_a * 3.0) * step(r, 0.45);
		vec2 cell = floor(p * 9.0 + floor(TIME * 0.25) * 3.0);
		float blip = step(0.93, h21(cell)) * step(r, 0.45) * smoothstep(0.08, 0.02, length(fract(p * 9.0) - 0.5));
		c += k * (rings * 0.45 + sweep * 0.5) + warm * blip * (0.4 + sweep * 2.0);
	} else if (is_role(screen_id, %SCREEN_STATUS%)) {
		float bars = 0.0;
		for (int i = 0; i < 3; i++) {
			float x0 = 0.18 + float(i) * 0.25;
			float lvl = i == 0 ? throttle : (i == 1 ? 0.7 + 0.05 * sin(TIME) : 0.55 + 0.1 * sin(TIME * 1.7));
			float inside = step(x0, uv.x) * step(uv.x, x0 + 0.13) * step(0.12, uv.y) * step(uv.y, 0.88);
			float fill = step(1.0 - (0.12 + lvl * 0.76), uv.y);
			float tick = step(0.5, fract(uv.y * 24.0));
			bars += inside * (0.15 + fill * tick * 0.85);
		}
		c += k * bars * 0.9;
	} else if (is_role(screen_id, %SCREEN_COMMS%)) {
		float wave = line_at(uv.y, 0.45 + 0.18 * sin(uv.x * 18.0 - TIME * 4.0) * sin(uv.x * 3.0 + TIME), 0.006, px);
		float rows = step(0.65, uv.y) * step(uv.y, 0.9) * step(0.5, fract(uv.y * 14.0));
		float text = rows * step(0.35, h21(floor(vec2(uv.x * 40.0, uv.y * 14.0)) + floor(TIME * 2.0)));
		c += k * wave * 0.9 + k * text * step(0.08, uv.x) * step(uv.x, 0.8) * 0.35;
	}
	c *= 0.9 + 0.1 * sin(uv.y * 420.0);
	ALBEDO = c * power * 2.2;
}
"""

const GLASS := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.75, 0.35);
uniform float base = 0.012;
uniform float edge = 0.12;
%NOISE%
void fragment() {
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 4.0);
	float smudge = vnoise(UV * 6.0) * vnoise(UV * 23.0);
	ALBEDO = tint * (base + fres * edge + smudge * base * 0.4);
}
"""


static func _shader(key: String, code: String) -> Shader:
	if _shaders.has(key):
		return _shaders[key]
	var source := code.replace("%NOISE%", NOISE)
	for role in ScreenRole:
		source = source.replace("%SCREEN_" + role + "%", "%d.0" % ScreenRole[role])
	var sh := Shader.new()
	sh.code = source
	_shaders[key] = sh
	return sh


static func _make(key: String, shader_key: String, code: String, params := {}) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = _shader(shader_key, code)
	for k in params:
		m.set_shader_parameter(k, params[k])
	_mats[key] = m
	return m


static func hull() -> ShaderMaterial:
	return _make("hull", "hull", HULL)


static func cockpit_frame() -> ShaderMaterial:
	return _make("cockpit_frame", "hull", HULL, {"panel": Vector2(0.32, 0.16), "seam_w": 0.0035, "seam_depth": 0.002, "coat": 0.1, "pin_w": 0.4, "vein_gain": 0.3})


static func canopy() -> ShaderMaterial:
	return _make("canopy", "canopy", CANOPY)


static func turbine() -> ShaderMaterial:
	return _make("turbine", "turbine", TURBINE)


static func beacon(color: Color, rate := 0.8) -> ShaderMaterial:
	return _make("beacon_%s_%s" % [color.to_html(), rate], "beacon", BEACON, {"color": color, "rate": rate})


static func plume() -> ShaderMaterial:
	return _make("plume", "plume", PLUME)


static func plume_bio() -> ShaderMaterial:
	return _make("plume_bio", "plume", PLUME, {
		"core": Color(1.0, 0.9, 0.7), "mid": Color(1.0, 0.38, 0.1), "tail": Color(0.8, 0.05, 0.2),
		"intensity": 2.0, "diamond_freq": 12.0})


static func bio() -> ShaderMaterial:
	return _make("bio", "bio", BIO)


static func bio_boss() -> ShaderMaterial:
	return _make("bio_boss", "bio", BIO, {
		"pattern_scale": 0.22, "wave_amp": 1.1, "wave_k": 0.42, "wave_speed": 1.5, "glow_gain": 1.4,
		"shell": Color(0.03, 0.03, 0.05), "flesh": Color(0.16, 0.035, 0.05)})


static func evo_fin() -> ShaderMaterial:
	return _make("evo_fin", "evo_fin", EVO_FIN)


static func core() -> ShaderMaterial:
	return _make("core", "core", CORE)


static func halo() -> ShaderMaterial:
	return _make("halo", "halo", HALO)


static func tracery() -> ShaderMaterial:
	return _make("tracery", "tracery", TRACERY)


static func screen() -> ShaderMaterial:
	return _make("screen", "screen", SCREEN)


static func glass(strength := 1.0) -> ShaderMaterial:
	return _make("glass_%s" % strength, "glass", GLASS, {"base": 0.012 * strength, "edge": 0.12 * strength})
