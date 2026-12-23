shader_type spatial;
// Holographic x-ray shell: see-through body with a glowing fresnel rim and a scan band sweeping upwards.
render_mode unshaded, cull_back, depth_draw_never, blend_mix;
uniform vec3 rim_color : source_color = vec3(0.10, 0.85, 1.0);
uniform float strength = 1.0;      // 0 = invisible, 1 = full x-ray
uniform float scan_speed = 0.35;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	float band = smoothstep(0.06, 0.0, abs(fract(wp.y * 0.9 - TIME * scan_speed) - 0.5) - 0.42);
	float grid = step(0.94, fract(wp.y * 14.0)) * 0.10 + step(0.96, fract((wp.x + wp.z) * 10.0)) * 0.06;
	ALBEDO = rim_color * (0.10 + f * 1.5 + band * 1.1 + grid);
	ALPHA = clamp((0.015 + f * 0.55 + band * 0.18 + grid * 0.5) * strength, 0.0, 0.85);
}
