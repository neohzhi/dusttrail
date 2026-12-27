shader_type sky;
// Sky: gradient, sun / moon with halo, two cloud layers with silver linings, stars, Milky Way and aurora curtains.
uniform vec3 top_col : source_color = vec3(0.25, 0.5, 0.85);
uniform vec3 hor_col : source_color = vec3(0.75, 0.85, 0.95);
uniform vec3 gnd_col : source_color = vec3(0.3, 0.3, 0.3);
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.4);
uniform vec3 sun_col : source_color = vec3(1.0, 0.95, 0.85);
uniform float cloud_cover = 0.45;
uniform float night = 0.0;
uniform float aurora = 0.0;
uniform float ash = 0.0;

float hash21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 3.1; a *= 0.5; } return v * 1.032; }

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 sd = normalize(sun_dir);
	float s = max(dot(d, sd), 0.0);
	vec3 col = h > 0.0 ? mix(hor_col, top_col, pow(clamp(h, 0.0, 1.0), 0.45)) : mix(hor_col, gnd_col, clamp(-h * 3.0, 0.0, 1.0));
	float day = 1.0 - night;
	col = mix(col, sun_col * 0.95, pow(s, 5.0) * (1.0 - clamp(h * 2.2, 0.0, 1.0)) * 0.42 * day);
	col += sun_col * day * (pow(s, 900.0) * 14.0 + pow(s, 60.0) * 0.35 + pow(s, 4.0) * 0.07);

	if (night > 0.01 && h > -0.02) {
		vec2 sp = d.xz / (abs(d.y) + 0.35) * 190.0;
		vec2 id = floor(sp);
		float r = hash21(id);
		float star = step(0.985, r) * smoothstep(0.42, 0.0, length(fract(sp) - 0.5));
		star *= 0.6 + 0.4 * sin(TIME * (1.0 + r * 3.0) + r * 60.0);
		float band = smoothstep(0.34, 0.0, abs(dot(d, normalize(vec3(0.62, 0.42, -0.66)))));
		float dust = fbm(d.xz * 6.0 + d.y * 3.0);
		col += vec3(0.35, 0.42, 0.70) * band * dust * dust * 0.30 * night;
		col += vec3(0.9, 0.93, 1.0) * star * (1.3 + band * 1.6) * night * smoothstep(-0.02, 0.12, h);
		// moon
		float md = dot(d, sd);
		float disk = smoothstep(0.99935, 0.99955, md);
		col = mix(col, vec3(1.5, 1.6, 1.85) * (0.75 + 0.35 * vnoise(d.xy * 190.0)), disk * night);
		col += vec3(0.30, 0.40, 0.65) * pow(s, 90.0) * 0.55 * night;
	}
	if (aurora > 0.01 && h > 0.02) {
		vec3 acc = vec3(0.0);
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			vec2 q = d.xz / (h + 0.30 + fi * 0.07);
			float wave = fbm(vec2(q.x * 0.9 + fi * 3.0 + TIME * 0.015, q.y * 0.25));
			float line = abs(q.y * 0.55 + sin(q.x * 1.3 + TIME * 0.05 + fi * 2.0) * 0.35 + (wave - 0.5) * 2.6 - (fi - 1.0) * 0.8);
			float curtain = smoothstep(0.55, 0.0, line);
			float rays = 0.45 + 0.9 * vnoise(vec2(q.x * 14.0 + TIME * 0.25, fi * 9.0));
			vec3 hue = mix(vec3(0.05, 1.0, 0.45), vec3(0.45, 0.20, 0.95), clamp(line * 2.0 + h - 0.25, 0.0, 1.0));
			acc += hue * curtain * curtain * rays;
		}
		col += acc * aurora * 0.55 * smoothstep(0.02, 0.22, h) * (1.0 - smoothstep(0.75, 1.0, h));
	}
	if (h > 0.005) {
		vec2 uv = d.xz / (h + 0.14) * 1.2 + vec2(7.0, 3.0) + TIME * vec2(0.004, 0.001);
		float c = fbm(uv * 0.75 + 0.6 * vec2(fbm(uv * 1.7), fbm(uv * 1.7 + 5.0)));
		float cov = smoothstep(1.0 - cloud_cover - 0.04, 1.0 - cloud_cover + 0.24, c);
		float thick = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.4, c);
		// light marched one step towards the sun gives lit edges and shaded bellies
		float c2 = fbm((uv + sd.xz * 0.22) * 0.75);
		float lit = clamp(0.75 + (c - c2) * 2.6 - thick * 0.30, 0.15, 1.35);
		vec3 base_c = mix(hor_col * 0.85, sun_col, 0.55 * day) * lit + top_col * 0.22;
		base_c += sun_col * pow(s, 12.0) * (1.0 - thick) * 1.3;
		vec3 cc = mix(base_c, top_col * 1.3 + hor_col * 0.45 * lit, night);
		cc = mix(cc, top_col * 0.7 + hor_col * 0.30 * lit * lit, ash);      // heavy ash clouds, lit red from below
		col = mix(col, cc, cov * smoothstep(0.005, 0.16, h) * 0.94);
		float wisp = smoothstep(0.55, 0.9, fbm(uv * vec2(0.35, 1.5) + 11.0)) * cloud_cover;
		col = mix(col, mix(hor_col, sun_col, 0.5) * 1.05, wisp * 0.30 * day * smoothstep(0.08, 0.4, h));
	}
	COLOR = col;
}
