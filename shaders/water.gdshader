shader_type spatial;
// Water: ripples + fresnel, plus shoreline foam / soft edge / depth tint from a baked depth map (see world.gd).
uniform vec4 shallow : source_color = vec4(0.18, 0.45, 0.52, 1.0);
uniform vec4 deep : source_color = vec4(0.04, 0.16, 0.26, 1.0);
uniform sampler2D depthmap : filter_linear, repeat_disable;
uniform float extent = 512.0;
varying vec3 wp;
float hash21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz; float t = TIME * 0.55;
	float d = texture(depthmap, p / extent + 0.5).r;          // metres of water above the ground here
	vec2 w1 = vec2(vnoise(p * 0.45 + vec2(t, 0.0)), vnoise(p * 0.45 + vec2(0.0, t * 0.8)));
	vec2 w2 = vec2(vnoise(p * 1.9 - vec2(t * 1.3, 0.0)), vnoise(p * 1.9 + vec2(0.0, -t)));
	float calm = smoothstep(0.0, 1.2, d);                       // ripples die down at the shore
	vec3 n = normalize(vec3(((w1.x - 0.5) * 0.55 + (w2.x - 0.5) * 0.3) * (0.4 + 0.6 * calm), 1.0, ((w1.y - 0.5) * 0.55 + (w2.y - 0.5) * 0.3) * (0.4 + 0.6 * calm)));
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	float depth_t = clamp(d / 5.0, 0.0, 1.0);
	vec3 col = mix(shallow.rgb, deep.rgb, clamp(0.25 + 0.5 * depth_t + 0.2 * w1.x, 0.0, 1.0));
	// shoreline foam: bands that drift in and out
	float wob = 0.12 * sin(TIME * 1.1 + p.x * 0.7 + p.y * 0.5) + 0.18 * (w2.y - 0.5);
	float foam = smoothstep(0.55, 0.0, d + wob) * step(0.0, d + 0.2);
	float foam2 = smoothstep(0.08, 0.0, abs(d - 0.9 - 0.35 * sin(TIME * 0.8 + p.x * 0.3))) * 0.35 * step(0.0, d);
	col = mix(col, vec3(0.93, 0.97, 1.0), clamp(foam + foam2, 0.0, 1.0) * (0.55 + 0.45 * w2.x));
	ALBEDO = col;
	ALPHA = mix(0.62, 0.93, fres);
	ALPHA = mix(ALPHA, 0.95, clamp(foam, 0.0, 1.0));
	ALPHA *= smoothstep(-0.05, 0.28, d);                          // soft edge instead of a hard cut where water meets the ground
	ROUGHNESS = mix(0.05, 0.6, clamp(foam, 0.0, 1.0)); SPECULAR = 0.9; METALLIC = 0.15;
}
