shader_type sky;
uniform vec3 top_col : source_color = vec3(0.25, 0.5, 0.85);
uniform vec3 hor_col : source_color = vec3(0.75, 0.85, 0.95);
uniform vec3 gnd_col : source_color = vec3(0.3, 0.3, 0.3);
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.4);
uniform vec3 sun_col : source_color = vec3(1.0, 0.95, 0.85);
uniform float cloud_cover = 0.45;
uniform vec3 cloud_col : source_color = vec3(1.0, 1.0, 1.0);

float hash21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * vnoise(p); p = p * 2.02 + vec2(11.3, 5.7); a *= 0.5; } return v * 1.0667; }

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = h > 0.0 ? mix(hor_col, top_col, pow(clamp(h, 0.0, 1.0), 0.45)) : mix(hor_col, gnd_col, clamp(-h * 3.0, 0.0, 1.0));
	vec3 sd = normalize(sun_dir);
	float s = max(dot(d, sd), 0.0);
	col = mix(col, sun_col * 0.95, pow(s, 5.0) * (1.0 - clamp(h * 2.2, 0.0, 1.0)) * 0.42);   // warm horizon glow towards the sun
	col += sun_col * (pow(s, 600.0) * 8.0 + pow(s, 16.0) * 0.22 + pow(s, 3.0) * 0.05);
	if (h > 0.005) {
		vec2 uv = d.xz / (h + 0.14) * 1.2 + vec2(7.0, 3.0);
		float c = fbm(uv * 0.9);
		float cov = smoothstep(1.0 - cloud_cover - 0.06, 1.0 - cloud_cover + 0.22, c);
		float lit = clamp(0.7 + 0.55 * dot(normalize(vec3(d.x, 0.35, d.z)), sd), 0.0, 1.25);
		float dens = smoothstep(0.0, 0.5, c - (1.0 - cloud_cover));
		vec3 cc = cloud_col * (0.62 + 0.42 * lit) * (1.0 - 0.18 * dens);
		col = mix(col, cc, cov * smoothstep(0.005, 0.18, h) * 0.92);
	}
	COLOR = col;
}
