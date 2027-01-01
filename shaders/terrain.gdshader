shader_type spatial;
// Terrain: procedural colour variation, generated normal + roughness maps (triplanar on cliffs), baked AO (CUSTOM0),
// road ruts, wet shores, water caustics, glowing lava cracks, snow sparkle and a fresnel rim on grazing slopes.
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 snow_tint : source_color = vec4(0.93, 0.96, 1.0, 1.0);
uniform vec4 rim_col : source_color = vec4(0.6, 0.7, 0.9, 1.0);
uniform vec3 strata_col : source_color = vec3(0.36, 0.33, 0.31);
uniform float water_level = -999.0;
uniform float caustics = 0.0;
uniform float lava = 0.0;
// meadows: the ground takes the grass colours wherever blades grow, so near and far read as one field
uniform sampler2D veg_mask : filter_linear, repeat_disable;
uniform float world_half = 640.0;
uniform vec4 forest_floor : source_color = vec4(0.12, 0.24, 0.10, 1.0);
uniform float forest_amt = 0.0;   // the steep outer rim is wooded: its ground reads as undergrowth, not bare rock
uniform float grid_n = 401.0;
uniform vec4 grass_lo : source_color = vec4(0.2, 0.5, 0.15, 1.0);
uniform vec4 grass_hi : source_color = vec4(0.5, 0.75, 0.2, 1.0);
uniform vec4 grass_tip : source_color = vec4(0.8, 0.9, 0.35, 1.0);
uniform vec4 bloom_col : source_color = vec4(1.0, 0.85, 0.2, 1.0);
varying vec3 wpos;
varying vec3 wnrm;
varying vec4 wts; // ice, snow, mud, sand
varying float ao;

float hash21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)));
	q = q * 1664525u + 1013904223u;
	q.x += q.y * 1664525u; q.y += q.x * 1664525u;
	q ^= q >> 16u;
	q.x += q.y * 1664525u; q.y += q.x * 1664525u;
	q ^= q >> 16u;
	return float((q.x ^ q.y) & 0xFFFFu) / 65535.0;
}
float hash12f(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float gnoise(vec2 p) {   // the same noise as flora_ring.gdshader
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12f(i), hash12f(i + vec2(1.0, 0.0)), f.x), mix(hash12f(i + vec2(0.0, 1.0)), hash12f(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec2 hash22(vec2 p) { return vec2(hash21(p), hash21(p + 37.0)); }
const mat2 ROT = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i); float b = hash21(i + vec2(1.0, 0.0)); float c = hash21(i + vec2(0.0, 1.0)); float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(vec2 p) { p = ROT * p; float v = 0.0; float a = 0.5; for (int i = 0; i < 3; i++) { v += a * vnoise(p); p = ROT * p * 2.03 + vec2(17.1, 9.2); a *= 0.5; } return v * 1.143; }
// animated cellular web: bright thin lines where cells meet (light focused by waves)
float web(vec2 p, float t) {
	vec2 i = floor(p); vec2 f = fract(p);
	float d1 = 8.0; float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.5 + 0.42 * sin(t + 6.2831 * hash22(i + g));
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return pow(1.0 - clamp(d2 - d1, 0.0, 1.0), 6.0);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wts = vec4(UV, UV2);
	ao = CUSTOM0.r;
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	float near_f = 1.0 - smoothstep(30.0, 140.0, dist);
	float mid_f = 1.0 - smoothstep(80.0, 340.0, dist);
	vec3 N = normalize(wnrm);
	float slope = 1.0 - N.y;
	float ice = wts.x; float snow = wts.y; float mud = wts.z; float sand = wts.w;

	float macro = fbm(p * 0.018);
	float n1 = fbm(p * 0.14);
	vec4 m1 = texture(mask_tex, p * 0.11);
	vec4 m2 = texture(mask_tex, ROT * p * 0.031);
	vec3 base = COLOR.rgb;
	float road = smoothstep(0.08, 0.7, COLOR.a);
	vec3 col = base * (0.66 + 0.66 * macro) * (0.82 + 0.36 * n1) * (0.80 + 0.40 * m1.r * m2.r * 2.0);
	// secondary hue drift so large fields are never one flat colour
	col = mix(col, col.gbr * 0.55 + col * 0.55, smoothstep(0.52, 0.78, m2.b) * 0.22 * (1.0 - snow) * (1.0 - ice));
	vec4 veg = texture(veg_mask, (p + world_half) / (world_half * 2.0) * ((grid_n - 1.0) / grid_n) + 0.5 / grid_n);
	float grassy = smoothstep(0.05, 0.75, veg.r) * (1.0 - road) * (1.0 - smoothstep(0.2, 0.4, slope));
	if (grassy > 0.001) {
		vec3 tone = mix(grass_lo.rgb, grass_hi.rgb, smoothstep(0.30, 0.72, gnoise(p * 0.021)));
		tone = mix(tone, grass_tip.rgb, smoothstep(0.62, 0.90, gnoise(p * 0.11)) * 0.45);
		tone *= mix(0.78, 1.02, smoothstep(20.0, 110.0, dist)) * (0.86 + 0.28 * m1.r) * (0.90 + 0.2 * n1);
		// far away the flower patches show as drifts of colour
		float drift = smoothstep(0.54, 0.78, gnoise(p * 0.055 + 13.7) * 0.7 + gnoise(p * 0.19 + 41.1) * 0.3 + veg.b * 0.22);
		tone = mix(tone, bloom_col.rgb, drift * (0.18 + 0.5 * smoothstep(45.0, 90.0, dist)) * smoothstep(0.35, 0.75, gnoise(p * 0.9)));
		col = mix(col, tone, grassy);
	}
	// pebbles and clumps
	float peb = smoothstep(0.30, 0.75, m1.g) * mid_f;
	col *= 1.0 - 0.24 * (1.0 - peb) * near_f * (1.0 - snow) * (1.0 - grassy);
	float rough = 0.86 + 0.24 * (m1.b - 0.5); float spec = 0.16;

	// triplanar weights for steep faces
	vec3 tw = pow(abs(N), vec3(4.0)); tw /= (tw.x + tw.y + tw.z);
	float rockm = smoothstep(0.20, 0.40, slope + (m1.r - 0.5) * 0.2) * (1.0 - sand * 0.9);
	float band = 0.5 + 0.5 * sin(wpos.y * 1.7 + n1 * 6.0 + vnoise(p * 0.3) * 3.0);
	vec4 mx = texture(mask_tex, wpos.zy * 0.07); vec4 mz = texture(mask_tex, wpos.xy * 0.07);
	vec4 mc = mx * tw.x + mz * tw.z + m1 * tw.y;
	vec3 rock = mix(strata_col, base * 0.9, 0.35) * (0.60 + 0.75 * mc.r) * mix(1.0, 0.72 + 0.46 * band, mid_f);
	rock *= 1.0 - 0.45 * smoothstep(0.35, 0.02, mc.a) * mid_f;          // cracks
	col = mix(col, rock, rockm * (1.0 - snow * 0.7) * (1.0 - ice));

	// sand ripples
	float rip_ph = (wpos.x * 0.8 + wpos.z * 0.45) * 2.6 + n1 * 12.0;
	col = mix(col, col * (0.90 + 0.20 * sin(rip_ph) * near_f), sand);
	// wet mud
	col = mix(col, col * vec3(0.62, 0.55, 0.50), mud);
	rough = mix(rough, 0.22 + 0.25 * m1.b, mud); spec = mix(spec, 0.6, mud);
	// snow
	col = mix(col, snow_tint.rgb * (0.82 + 0.22 * m2.r), snow * 0.62);
	float woods = smoothstep(476.0, 525.0, length(p) + (gnoise(p * 0.05) - 0.5) * 30.0) * forest_amt;
	col = mix(col, forest_floor.rgb * (0.65 + 0.7 * gnoise(p * 0.19)), woods);
	rough = mix(rough, 0.62, snow);
	float sparkle = 0.0;
	if (snow > 0.05 && near_f > 0.01) { sparkle = step(0.9935, vnoise(p * 40.0 + VIEW.xy * 14.0)) * snow * near_f; }
	// ice
	col = mix(col, col * vec3(0.66, 0.86, 1.08) + vec3(0.02, 0.07, 0.12), ice);
	col = mix(col, vec3(0.80, 0.92, 1.0), ice * smoothstep(0.12, 0.0, m2.a) * 0.7);
	rough = mix(rough, 0.04, ice); spec = mix(spec, 1.0, ice);
	// race road
	if (road > 0.01) {
		float worn = smoothstep(0.35, 0.65, fbm(p * 0.35));
		vec3 packed = mix(base * 0.76, base * 1.14, worn) * (0.80 + 0.40 * m1.r);
		packed += base * smoothstep(0.55, 0.85, m1.g) * 0.28 * near_f;       // loose stones
		packed = mix(packed, packed * vec3(0.76, 0.72, 0.68), 0.4 * (1.0 - smoothstep(0.55, 1.0, road)));
		col = mix(col, packed, road);
		col *= 1.0 - 0.20 * road * smoothstep(0.45, 0.8, vnoise(p * 0.22)) * near_f;
		rough = mix(rough, 0.74 - 0.3 * smoothstep(0.55, 0.8, m2.b), road);
		spec = mix(spec, 0.3, road);
	}

	// shore wetness + caustics below the water line
	float below = water_level - wpos.y;
	float wet = smoothstep(-0.9, 0.1, below) * step(-500.0, water_level);
	col *= 1.0 - 0.34 * wet;
	rough = mix(rough, 0.12, wet * (1.0 - lava)); spec = mix(spec, 0.55, wet);
	vec3 glow = vec3(0.0);
	if (caustics > 0.01 && below > 0.0 && mid_f > 0.01) {
		vec2 cp = p * 0.55 + vec2(sin(p.y * 0.3 + TIME * 0.5), cos(p.x * 0.3 + TIME * 0.4)) * 0.35;
		float c = web(cp, TIME * 1.3) * 0.7 + web(cp * 1.7 + 5.0, -TIME * 1.7) * 0.5;
		glow += vec3(0.55, 0.95, 0.90) * c * caustics * smoothstep(0.0, 0.5, below) * exp(-below * 0.28) * mid_f * 0.75;
	}
	// glowing lava cracks on dark ground
	if (lava > 0.01) {
		float heat = smoothstep(0.54, 0.70, fbm(p * 0.035 + 4.0)) + smoothstep(9.0, 0.0, wpos.y - water_level);
		float crack = smoothstep(0.13, 0.0, texture(mask_tex, p * 0.045).a);
		float pulse = 0.75 + 0.25 * sin(TIME * 1.4 + m2.r * 12.0);
		glow += vec3(2.2, 0.52, 0.07) * crack * clamp(heat, 0.0, 1.0) * pulse * (1.0 - road) * lava;
		col = mix(col, col * 0.55, crack);
	}

	// normal mapping: detail normals projected from above, blended with side projections on cliffs
	float bump_f = 1.0 - smoothstep(45.0, 220.0, dist);
	vec3 nw = N;
	if (bump_f > 0.01) {
		vec2 ny = texture(normal_tex, p * 0.16).xy * 2.0 - 1.0;
		ny += (texture(normal_tex, ROT * p * 0.71).xy * 2.0 - 1.0) * 0.7;
		vec2 nx = texture(normal_tex, wpos.zy * 0.12).xy * 2.0 - 1.0;
		vec2 nz = texture(normal_tex, wpos.xy * 0.12).xy * 2.0 - 1.0;
		vec3 d = vec3(ny.x, 0.0, ny.y) * tw.y + (vec3(0.0, -nx.y, nx.x) * tw.x + vec3(nz.x, -nz.y, 0.0) * tw.z) * 2.0;
		float k = mix(0.55, 0.06, ice) * mix(1.0, 0.35, road) * mix(1.0, 0.45, snow);
		nw = normalize(N + d * k * bump_f);
		nw = normalize(nw + vec3(0.0, 0.0, cos(rip_ph)) * sand * (1.0 - road) * 0.22 * near_f);
	}
	// Close-up gravel: one stone per cell (no neighbour search, so it costs a couple of hashes), each with its own
	// rounded normal so the low sun picks it out. It is gone before a stone gets small enough to shimmer.
	float close_f = (1.0 - smoothstep(9.0, 30.0, dist)) * (1.0 - snow) * (1.0 - ice) * (1.0 - grassy) * (1.0 - rockm);
	if (close_f > 0.01) {
		for (int layer = 0; layer < 2; layer++) {
			vec2 q = (layer == 0 ? p : ROT * p) * (layer == 0 ? 2.1 : 5.3);
			vec2 cell = floor(q);
			vec2 h2 = hash22(cell);
			float size = 0.07 + 0.19 * h2.x * h2.x;
			vec2 d = fract(q) - 0.5 - (hash22(cell + 31.7) - 0.5) * (1.0 - 2.0 * size);
			// squash, turn and roughen each outline so no two stones read as the same round bead
			float turn = h2.x * 6.2831;
			vec2 e = vec2(cos(turn) * d.x + sin(turn) * d.y, cos(turn) * d.y - sin(turn) * d.x) * vec2(0.82, 1.35);
			float stone = (1.0 - smoothstep(size * 0.7, size, length(e) + (vnoise(q * 7.0) - 0.5) * size * 0.9)) * step(0.52, h2.y) * close_f;
			if (stone > 0.001) {
				vec2 out_dir = layer == 0 ? d : d * ROT;
				col = mix(col, col * (0.62 + 0.85 * fract(h2.x * 7.31)), stone);
				nw = normalize(nw + vec3(out_dir.x, 0.0, out_dir.y) / size * 0.42 * stone);
				rough = mix(rough, 0.6, stone * 0.5);
			}
			// contact shadow hugging the stone
			col *= 1.0 - 0.18 * close_f * step(0.52, h2.y) * smoothstep(size * 1.55, size, length(d)) * (1.0 - stone);
		}
	}
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	glow += rim_col.rgb * fres * (0.05 + 0.10 * (snow + ice)) * (1.0 - road);
	NORMAL = (VIEW_MATRIX * vec4(nw, 0.0)).xyz;
	ALBEDO = col * mix(1.0, ao, 0.55);
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = clamp(rough, 0.03, 1.0); SPECULAR = spec;
	EMISSION = glow + vec3(sparkle * 1.6);
}
