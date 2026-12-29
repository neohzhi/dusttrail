shader_type sky;
// Painted-anime sky: three-stop gradient, towering cumulus on the horizon, scattered puffs and cirrus overhead,
// sun with halo, moon, stars, nebula, aurora and rainbow. All noise comes from one seamless texture sampled with
// an explicit LOD, so there are no hash-precision cracks and no derivative seam where the azimuth wraps.
uniform vec3 top_col : source_color = vec3(0.16, 0.38, 0.82);
uniform vec3 mid_col : source_color = vec3(0.35, 0.62, 0.92);
uniform vec3 hor_col : source_color = vec3(0.75, 0.86, 0.95);
uniform vec3 gnd_col : source_color = vec3(0.4, 0.45, 0.5);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shade : source_color = vec3(0.55, 0.66, 0.85);
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.4);
uniform vec3 sun_col : source_color = vec3(1.0, 0.95, 0.85);
uniform float cloud_cover = 0.45;
uniform float night = 0.0;
uniform float aurora = 0.0;
uniform float rainbow = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

vec3 N(vec2 uv) { return textureLod(noise_tex, uv, 0.0).rgb; }
vec3 NL(vec2 uv) { return textureLod(noise_tex, uv, 1.6).rgb; }   // softened: broad cloud masses

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 d = EYEDIR;
	float el = d.y;
	vec3 sd = normalize(sun_dir);
	float s = max(dot(d, sd), 0.0);
	float day = 1.0 - night;
	float t = TIME * 0.0011;

	vec3 col = mix(hor_col, mid_col, smoothstep(0.0, 0.20, el));
	col = mix(col, top_col, smoothstep(0.12, 0.80, el));
	// warm light pooling along the horizon under the sun
	vec2 flat_d = normalize(d.xz + vec2(0.00001));
	float toward = max(dot(flat_d, normalize(sd.xz + vec2(0.00001))), 0.0);
	col = mix(col, sun_col, pow(toward, 4.0) * exp(-abs(el) * 6.0) * 0.38 * day);
	col += sun_col * day * (pow(s, 500.0) * 1.6 + pow(s, 40.0) * 0.22 + pow(s, 6.0) * 0.06);

	if (night > 0.01 && el > -0.05) {
		vec3 w = d * d;
		vec3 nb = N(d.xy * 0.8 + 0.2) * w.z + N(d.yz * 0.8 + 0.5) * w.x + N(d.zx * 0.8 + 0.8) * w.y;
		float band = exp(-pow(dot(d, normalize(vec3(0.62, 0.45, -0.64))) * 2.6, 2.0));
		float neb = smoothstep(0.34, 0.86, nb.z * 0.65 + nb.x * 0.45);
		col += mix(vec3(0.05, 0.17, 0.55), vec3(0.34, 0.12, 0.52), smoothstep(0.3, 0.7, nb.y)) * neb * band * night;
		col += vec3(0.08, 0.55, 0.62) * pow(neb, 4.0) * band * 0.55 * night;
		for (int i = 0; i < 2; i++) {
			vec3 q = d * (i == 0 ? 330.0 : 120.0);
			float r = hash13(floor(q));
			float star = step(i == 0 ? 0.994 : 0.9975, r) * smoothstep(0.5, 0.08, length(fract(q) - 0.5));
			star *= 0.7 + 0.3 * sin(TIME * (1.0 + r * 3.0) + r * 90.0);
			col += vec3(0.85, 0.92, 1.0) * star * (i == 0 ? 0.9 + band : 2.2) * night * smoothstep(-0.02, 0.1, el);
		}
		float disk = smoothstep(0.99930, 0.99952, dot(d, sd));
		col = mix(col, vec3(1.5, 1.6, 1.85) * (0.7 + 0.4 * N(d.xy * 6.0).y), disk * night);
		col += vec3(0.28, 0.40, 0.68) * pow(s, 80.0) * 0.55 * night;
	}
	if (aurora > 0.01 && el > 0.02) {
		vec3 acc = vec3(0.0);
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			vec2 q = d.xz / (el + 0.30 + fi * 0.07);
			float wave = N(vec2(q.x * 0.11 + fi * 0.37 + t, q.y * 0.03)).z;
			float line = abs(q.y * 0.55 + sin(q.x * 1.3 + TIME * 0.05 + fi * 2.0) * 0.35 + (wave - 0.5) * 2.6 - (fi - 1.0) * 0.8);
			float curtain = smoothstep(0.55, 0.0, line);
			float rays = 0.35 + 1.2 * N(vec2(q.x * 0.9 + t * 4.0, fi * 0.31)).y;
			acc += mix(vec3(0.05, 1.0, 0.5), vec3(0.45, 0.2, 0.95), clamp(line * 2.0 + el - 0.25, 0.0, 1.0)) * curtain * curtain * rays;
		}
		col += acc * aurora * 0.5 * smoothstep(0.02, 0.22, el) * (1.0 - smoothstep(0.75, 1.0, el));
	}

	float cover = 0.0;
	if (el > -0.04) {
		// cirrus and scattered puffs on a dome projection (no stretching towards the horizon)
		vec2 p = d.xz / (1.0 + max(el, 0.0)) * 0.72 + vec2(t * 1.2, t * 0.6);
		vec2 wp = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;
		float wisp = smoothstep(0.52, 0.9, N(wp * vec2(0.45, 1.9)).z) * smoothstep(0.1, 0.45, el);
		col = mix(col, mix(cloud_lit, sun_col, 0.3), wisp * 0.34 * day);
		float a = NL(p).x * 0.90 + N(p * 3.0 + 0.21).y * 0.13;
		float th = 0.96 - cloud_cover * 0.52;
		float puff = smoothstep(th, th + 0.055, a) * smoothstep(0.12, 0.34, el);
		if (puff > 0.001) {
			vec2 sp = p + normalize(sd.xz / (1.0 + max(sd.y, 0.0)) * 0.72 - p + vec2(0.0001)) * 0.018;
			float a2 = NL(sp).x * 0.90 + N(sp * 3.0 + 0.21).y * 0.13;
			float lit = clamp(0.55 + (a - a2) * 5.0 + (a - th) * 1.2, 0.0, 1.0);
			vec3 cc = mix(cloud_shade, cloud_lit, lit);
			cc += sun_col * pow(s, 14.0) * (1.0 - smoothstep(th, th + 0.3, a)) * 0.8 * day;
			col = mix(col, cc, puff * 0.96);
			cover = puff;
		}
		// towering cumulus along the horizon, in azimuth/elevation space (integer repeats: seamless)
		float az = atan(d.x, d.z) / TAU;
		float rise = smoothstep(0.36, 0.72, N(vec2(az * 2.0 + 0.13, 0.41)).z);
		float top = (0.17 + 0.38 * rise) * clamp(cloud_cover * 1.7, 0.3, 1.15);
		float k = max(el, 0.0) / top;
		if (k < 1.5) {
			vec2 uv = vec2(az * 6.0 + t * 0.6, el * 1.35);
			float dens = NL(uv).x * 0.86 + N(uv * 3.0 + 0.37).y * 0.16;
			float thr = mix(0.18, 0.88, smoothstep(0.15, 1.25, k));
			float c = smoothstep(thr, thr + 0.045, dens) * smoothstep(-0.04, 0.02, el);
			if (c > 0.001) {
				float saz = atan(sd.x, sd.z) / TAU - az;
				saz -= floor(saz + 0.5);
				vec2 lu = uv + normalize(vec2(saz * 6.0, 0.6)) * 0.02;
				float d2 = NL(lu).x * 0.86 + N(lu * 3.0 + 0.37).y * 0.16;
				float lit = clamp(0.48 + (dens - d2) * 4.0 + (k - 0.45) * 0.6, 0.0, 1.0);
				vec3 cc = mix(cloud_shade, cloud_lit, smoothstep(0.05, 0.95, lit));
				cc += sun_col * pow(s, 10.0) * (1.0 - smoothstep(thr, thr + 0.25, dens)) * day;
				cc = mix(cc, hor_col, (1.0 - smoothstep(0.0, 0.10, el)) * 0.7);
				col = mix(col, cc, c);
				cover = max(cover, c);
			}
		}
	}
	col += sun_col * smoothstep(0.99955, 0.99975, dot(d, sd)) * 9.0 * day * (1.0 - cover);

	if (rainbow > 0.01 && el > 0.0) {
		float ang = degrees(acos(clamp(dot(d, normalize(vec3(-sd.x, -0.42, -sd.z))), -1.0, 1.0)));
		float x = (ang - 40.0) / 4.2;
		if (x > 0.0 && x < 1.0) {
			vec3 hue = clamp(abs(fract((1.0 - x) * 0.82 + vec3(1.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
			col = mix(col, hue * 0.9 + 0.25, sin(x * PI) * 0.34 * rainbow * smoothstep(0.0, 0.12, el));
		}
	}
	col = mix(col, gnd_col, smoothstep(0.0, -0.28, el));
	COLOR = col;
}
