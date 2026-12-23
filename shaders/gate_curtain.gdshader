shader_type spatial;
// Soft scrolling "light curtain" between the posts of the next race gate.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.3, 1.0, 0.5, 1.0);
uniform float strength = 0.85;

void fragment() {
	float side = smoothstep(0.0, 0.07, UV.x) * smoothstep(1.0, 0.93, UV.x);
	float down = pow(1.0 - UV.y, 1.6);                              // bright at the top bar, fading to the ground
	float bands = 0.55 + 0.45 * sin(UV.y * 26.0 + TIME * 2.6);      // bands rising towards the bar
	float lines = 0.7 + 0.3 * smoothstep(0.75, 1.0, sin(UV.x * 60.0));
	ALBEDO = tint.rgb;
	ALPHA = clamp(side * down * bands * lines * strength, 0.0, 1.0);
}
