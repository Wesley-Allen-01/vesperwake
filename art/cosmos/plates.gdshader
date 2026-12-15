shader_type spatial;
render_mode cull_disabled;
uniform sampler2D panels : filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
    vec3 paint = texture(panels, UV).rgb;
    ALBEDO = COLOR.rgb * (paint.r * 1.63);
    METALLIC = 0.49;
    ROUGHNESS = 0.25 + paint.b * 0.44;
    vec2 delta = vec2(dFdx(paint.g), dFdy(paint.g));
    NORMAL = normalize(NORMAL + vec3(-delta, 0.0) * 0.76);
    // Self-lit windows and recessed guide strips use the vertex alpha channel.
    EMISSION = COLOR.rgb * (1.0 - COLOR.a) * 5.0;
}
