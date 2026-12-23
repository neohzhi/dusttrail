shader_type spatial;
// Terrain: macro colour variation, slope strata, packed-dirt road with wheel ruts (vertex alpha = road weight),
// wet mud, sparkling snow, glossy ice, sand ripples and a micro-normal that fades with distance.
uniform vec4 snow_tint : source_color = vec4(0.93, 0.96, 1.0, 1.0);
varying vec3 wpos;
varying vec3 wnrm;
varying vec4 wts; // ice, snow, mud, sand

float hash21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)));
	q = q * 1664525u + 1013904223u;
	q.x += q.y * 1664525u; q.y += q.x * 1664525u;
	q ^= q >> 16u;
	q.x += q.y * 1664525u; q.y += q.x * 1664525u;
	q ^= q >> 16u;
	return float((q.x ^ q.y) & 0xFFFFu) / 65535.0;
}
const mat2 ROT = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i); float b = hash21(i + vec2(1.0, 0.0)); float c = hash21(i + vec2(0.0, 1.0)); float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(vec2 p) { p = ROT * p; float v = 0.0; float a = 0.5; for (int i = 0; i < 3; i++) { v += a * vnoise(p); p = ROT * p * 2.03 + vec2(17.1, 9.2); a *= 0.5; } return v * 1.143; }
float fbm2(vec2 p) { p = ROT * p; return (0.5 * vnoise(p) + 0.25 * vnoise(ROT * p * 2.03 + vec2(17.1, 9.2))) * 1.333; }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wts = vec4(UV, UV2);
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	float near_f = 1.0 - smoothstep(25.0, 120.0, dist);
	float mid_f = 1.0 - smoothstep(70.0, 300.0, dist);
	float macro = fbm(p * 0.018);                // big patches of colour
	float n1 = fbm(p * 0.14);
	float n2 = 0.5;
	if (mid_f > 0.01) { n2 = mix(0.5, fbm(p * 0.8), mid_f); }
	float n3 = 0.5;
	float n4 = 0.5;
	if (near_f > 0.01) { n3 = mix(0.5, vnoise(ROT * p * 4.5), near_f); n4 = mix(0.5, vnoise(ROT * ROT * p * 19.0), near_f); }
	vec3 base = COLOR.rgb;
	float road = smoothstep(0.08, 0.7, COLOR.a);
	vec3 col = base * (0.62 + 0.70 * macro) * (0.80 + 0.40 * n1) * (0.92 + 0.16 * n2);
	float ice = wts.x; float snow = wts.y; float mud = wts.z; float sand = wts.w;
	float rough = 0.96; float spec = 0.12;
	vec3 N = normalize(wnrm);
	float slope = 1.0 - N.y;
	// rock strata on steep faces: banded, with darker cracks
	float rockm = smoothstep(0.20, 0.40, slope + (n2 - 0.5) * 0.12 * mid_f) * (1.0 - sand * 0.9);
	float band = 0.5 + 0.5 * sin(wpos.y * 2.3 + n1 * 6.0 + vnoise(p * 0.3) * 3.0);
	vec3 rock = mix(vec3(0.36, 0.33, 0.31), base * 0.9, 0.35) * (0.62 + 0.55 * n2) * mix(1.0, 0.78 + 0.34 * band, mid_f);
	rock *= 1.0 - 0.28 * smoothstep(0.62, 0.9, vnoise(p * 2.2 + wpos.y * 0.7)) * near_f;
	col = mix(col, rock, rockm * (1.0 - snow * 0.7) * (1.0 - ice));
	col *= 0.90 + 0.20 * n4;
	// sand ripples
	float rip = mix(0.0, sin((wpos.x * 0.8 + wpos.z * 0.45) * 2.6 + n1 * 12.0), near_f);
	col = mix(col, col * (0.86 + 0.18 * rip), sand);
	// wet mud
	col = mix(col, col * vec3(0.62, 0.55, 0.50) * (0.85 + 0.3 * n3), mud);
	rough = mix(rough, 0.28, mud); spec = mix(spec, 0.6, mud);
	// snow + sparkle
	col = mix(col, snow_tint.rgb * (0.86 + 0.14 * n2), snow * 0.62);
	float sparkle = 0.0;
	if (snow > 0.05 && near_f > 0.01) { sparkle = step(0.9935, vnoise(p * 40.0)) * snow * near_f; }
	// ice
	col = mix(col, col * vec3(0.78, 0.92, 1.08) + vec3(0.03, 0.07, 0.11), ice);
	rough = mix(rough, 0.05, ice); spec = mix(spec, 1.0, ice);
	// race road: packed, slightly lighter centre, darker tyre-worn bands, loose gravel at the shoulder
	float rut = 0.0;
	if (road > 0.01) {
		float lane = vnoise(p * vec2(0.22, 0.22));
		float worn = smoothstep(0.35, 0.65, fbm(p * 0.35));
		vec3 packed = mix(base * 0.78, base * 1.12, worn) * (0.85 + 0.3 * n4);
		packed = mix(packed, packed * vec3(0.78, 0.74, 0.70), 0.35 * (1.0 - smoothstep(0.55, 1.0, road)));
		col = mix(col, packed, road);
		rut = road * smoothstep(0.45, 0.8, lane) * near_f;
		col *= 1.0 - 0.18 * rut;
		rough = mix(rough, 0.82, road);
	}
	// micro bump
	float bump_f = 1.0 - smoothstep(35.0, 160.0, dist);
	vec3 nw = N;
	if (bump_f > 0.01) {
		vec2 e = vec2(0.22, 0.0);
		float h0 = fbm2(p * 1.7); float hx = fbm2((p + e.xy) * 1.7); float hz = fbm2((p + e.yx) * 1.7);
		vec3 bump = vec3(-(hx - h0), 0.0, -(hz - h0)) * mix(0.85, 0.2, ice) * bump_f * (1.0 + 0.8 * rockm);
		nw = normalize(N + bump);
	}
	// cheap contact darkening in creases for depth
	col *= 1.0 - 0.18 * smoothstep(0.1, 0.5, slope) * (1.0 - rockm);
	NORMAL = (VIEW_MATRIX * vec4(nw, 0.0)).xyz;
	ALBEDO = col; ROUGHNESS = rough; SPECULAR = spec;
	EMISSION = vec3(sparkle * 0.9);
}
