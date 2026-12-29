shader_type spatial;
// Stunt ramp deck: worn planks with seams and bolts, painted chevrons pointing up the ramp and a hazard lip.
render_mode cull_disabled;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float ramp_len = 10.0;
uniform float ramp_wid = 9.0;
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = NORMAL; }
void fragment() {
	bool deck = ln.y > 0.45;
	vec2 uv = deck ? vec2(lp.x, lp.z) : vec2(lp.z + lp.x, lp.y * 2.0);
	float plank = floor(uv.y / 0.55);
	float seam = smoothstep(0.035, 0.0, abs(fract(uv.y / 0.55) - 0.5) - 0.455);
	float tone = fract(sin(plank * 91.7) * 4375.5);
	vec4 m = texture(mask_tex, vec2(uv.x * 0.06 + tone, uv.y * 0.5));
	vec3 col = mix(vec3(0.20, 0.11, 0.05), vec3(0.42, 0.26, 0.12), tone * 0.6 + m.r * 0.5);
	col *= 1.0 - 0.55 * (1.0 - seam);
	vec3 glow = vec3(0.0);
	float metal = 0.0; float rough = 0.72;
	float bolt = 1.0 - smoothstep(0.045, 0.06, length(vec2(abs(abs(lp.x) - ramp_wid * 0.42), (fract(uv.y / 0.55) - 0.5) * 0.55)));
	col = mix(col, vec3(0.55, 0.57, 0.62), bolt); metal = bolt * 0.9;
	if (deck) {
		float c = fract((lp.z + abs(lp.x) * 0.55) / 3.2);
		float chev = step(c, 0.22) * step(abs(lp.x), ramp_wid * 0.30) * step(1.2, lp.z) * step(lp.z, ramp_len - 1.6);
		col = mix(col, vec3(0.95, 0.62, 0.05) * (0.75 + 0.35 * m.r), chev * smoothstep(0.15, 0.45, m.r + 0.2));
		float edge = step(ramp_wid * 0.5 - 0.45, abs(lp.x));
		float lip = step(ramp_len - 1.1, lp.z);
		float stripe = step(0.5, fract((lp.x + lp.z) * 1.35));
		vec3 hazard = mix(vec3(0.03), vec3(0.95, 0.55, 0.02), stripe);
		col = mix(col, hazard, max(edge, lip));
		glow = vec3(1.0, 0.45, 0.05) * lip * stripe * (0.5 + 0.5 * sin(TIME * 4.0)) * 0.9;
	} else {
		col *= 0.62;
		col = mix(col, vec3(0.95, 0.42, 0.04), step(ramp_len * 0.5, lp.z) * step(0.82, fract(lp.z / 1.6)) * 0.8);
	}
	ALBEDO = col; ROUGHNESS = rough - metal * 0.4; METALLIC = metal;
	EMISSION = glow;
	NORMAL_MAP = texture(normal_tex, uv * 0.28).xyz;
	NORMAL_MAP_DEPTH = 0.6;
}
