shader_type spatial;
// Ghost preview of the *next* upgrade tier (pulsing hologram) and the expanding scan ring of the upgrade animation.
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec3 tint : source_color = vec3(0.2, 0.9, 1.0);
uniform float pulse_speed = 2.4;
uniform float strength = 1.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float f = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.6);
	float p = 0.55 + 0.45 * sin(TIME * pulse_speed);
	float lines = step(0.5, fract(wp.y * 22.0 + TIME * 0.8)) * 0.25;
	ALBEDO = tint * (0.5 + f * 1.4 + lines) * p * strength;
	ALPHA = clamp((0.25 + f) * strength, 0.0, 1.0);
}
