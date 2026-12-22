shader_type spatial;
render_mode cull_disabled;
#include "res://art/cosmos/contract.gdshaderinc"
uniform sampler2D panels : filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
    vec3 packed_tile = texture(panels, UV).rgb;
    float paint = packed_tile[PANEL_PAINT_CHANNEL];
    float height = packed_tile[PANEL_HEIGHT_CHANNEL];
    float gloss = packed_tile[PANEL_GLOSS_CHANNEL];
    ALBEDO = COLOR.rgb * (paint * 1.63);
    METALLIC = 0.49;
    ROUGHNESS = 0.25 + gloss * 0.44;
    vec2 delta = vec2(dFdx(height), dFdy(height));
    NORMAL = normalize(NORMAL + vec3(-delta, 0.0) * 0.76);
    // Self-lit windows and recessed guide strips use the vertex alpha channel.
    EMISSION = COLOR.rgb * (1.0 - COLOR.a) * 5.0;
}
