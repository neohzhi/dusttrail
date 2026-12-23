shader_type spatial;
// Nitro pad: glowing chevrons that scroll in the direction of travel (+Z of the mesh is "forward").
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float strength = 1.0;

void fragment() {
	vec2 uv = UV;
	float edge = smoothstep(0.0, 0.08, uv.x) * smoothstep(1.0, 0.92, uv.x) * smoothstep(0.0, 0.05, uv.y) * smoothstep(1.0, 0.95, uv.y);
	float c = abs(uv.x - 0.5) * 1.6;
	float band = sin((uv.y + c) * 18.0 - TIME * 5.0);   // tip of every chevron leads toward +Z, the way the stripes scroll
	float chev = smoothstep(0.15, 0.9, band);
	float rim = 1.0 - smoothstep(0.0, 0.06, min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)));
	float a = (chev * 0.85 + rim * 0.9 + 0.12) * edge * strength;
	ALBEDO = tint.rgb * (1.0 + chev * 0.6);
	ALPHA = clamp(a, 0.0, 1.0);
}
