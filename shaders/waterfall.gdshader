shader_type spatial;
// Falling water: two scrolling streak layers, foamy lip and base, soft edges; lit by its own emission so it glows in mist.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.82, 0.93, 1.0, 1.0);
uniform float bright = 1.0;
void fragment() {
	float a = texture(mask_tex, vec2(UV.x * 2.2, UV.y * 0.55 - TIME * 0.55)).r;
	float b = texture(mask_tex, vec2(UV.x * 4.7 + 0.3, UV.y * 1.1 - TIME * 0.95)).r;
	float streak = smoothstep(0.30, 0.80, a * 0.6 + b * 0.55);
	float edge = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float ends = smoothstep(0.82, 1.0, UV.y) + smoothstep(0.10, 0.0, UV.y);
	ALBEDO = tint.rgb * (0.55 + 0.6 * streak + 0.4 * ends) * bright;
	ALPHA = clamp(edge * (0.42 + 0.58 * streak + ends * 0.5), 0.0, 0.96);
}
