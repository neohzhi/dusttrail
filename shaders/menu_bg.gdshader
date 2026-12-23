shader_type canvas_item;
// Menu backdrop: dusk sky, big low sun, layered dune ridges and slow drifting dust.
uniform vec3 sky_top : source_color = vec3(0.05, 0.04, 0.12);
uniform vec3 sky_mid : source_color = vec3(0.45, 0.13, 0.22);
uniform vec3 sky_low : source_color = vec3(1.0, 0.45, 0.18);
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }
void fragment() {
	vec2 uv = UV;
	float asp = 16.0 / 9.0;
	vec3 col = mix(sky_low, sky_mid, smoothstep(0.62, 0.30, uv.y));
	col = mix(col, sky_top, smoothstep(0.38, 0.0, uv.y));
	vec2 sp = vec2((uv.x - 0.66) * asp, uv.y - 0.60);
	float d = length(sp);
	col += vec3(1.0, 0.62, 0.25) * exp(-d * 3.2) * 0.75;
	col = mix(col, vec3(1.0, 0.93, 0.74), smoothstep(0.115, 0.105, d));
	// streaky clouds
	float cl = vn(vec2(uv.x * 3.0 + TIME * 0.01, uv.y * 14.0)) * vn(vec2(uv.x * 7.0 - TIME * 0.02, uv.y * 30.0));
	col += vec3(1.0, 0.5, 0.35) * smoothstep(0.25, 0.6, cl) * smoothstep(0.55, 0.3, uv.y) * 0.22;
	// ridges, far to near
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		float y0 = 0.62 + fi * 0.09;
		float r = y0 - 0.035 * sin(uv.x * (3.0 + fi * 1.7) + fi * 2.1 + TIME * 0.0) - 0.02 * sin(uv.x * (9.0 + fi * 3.0) + fi) - 0.04 * fi * vn(vec2(uv.x * 2.0 + fi * 5.0, 0.5));
		float m = smoothstep(r, r + 0.004, uv.y);
		vec3 rc = mix(vec3(0.30, 0.08, 0.15), vec3(0.015, 0.012, 0.03), fi / 3.0);
		rc += vec3(0.9, 0.35, 0.12) * (0.10 - fi * 0.025) * smoothstep(r + 0.06, r, uv.y);
		col = mix(col, rc, m);
	}
	// dust motes
	vec2 q = vec2(uv.x * 40.0 - TIME * 0.6, uv.y * 22.0 + sin(uv.x * 6.0 + TIME * 0.3));
	col += vec3(1.0, 0.7, 0.5) * step(0.985, h21(floor(q))) * 0.35 * smoothstep(0.45, 0.8, uv.y);
	col *= 1.0 - 0.55 * smoothstep(0.55, 1.1, length((uv - 0.5) * vec2(1.0, 1.15)));
	COLOR = vec4(col, 1.0);
}
