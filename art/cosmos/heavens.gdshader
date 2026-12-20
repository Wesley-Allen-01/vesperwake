shader_type sky;
#include "res://art/cosmos/contract.gdshaderinc"
// The sun direction comes from source/contract.json, the same value the offline bake paints its glare around.
// All distant light is integrated offline except the HDR solar disc and diffraction.
uniform sampler2D vault : source_color, filter_linear, repeat_enable;
void sky() {
    vec3 d = EYEDIR;
    vec2 uv = vec2(atan(d.x, -d.z) * (0.5 / PI), -asin(clamp(d.y, -1.0, 1.0)) / PI) + vec2(0.5);
    vec3 radiance = textureLod(vault, uv, 0.0).rgb;
    vec3 sol = normalize(SKY_SUN_DIRECTION);
    vec3 v = d - sol;
    float r2 = dot(v,v);
    vec3 beam = vec3(1.0, 0.604, 0.286) * (0.55 * exp(-r2 * 850.0) + 2.15 * exp(-r2 * 6250.0));
    float disc = 1.0 - smoothstep(0.000031, 0.000044, r2);
    COLOR = radiance + beam + vec3(8.0, 6.25, 4.75) * disc;
}
