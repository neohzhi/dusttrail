shader_type spatial;
// Scenery set pieces: vertex colour plus a surface pattern picked by vertex alpha (art_src/props_scenery.py):
// 0 window or flame (glows), 0.25 planks, 0.5 roof tiles, 0.75 stone blocks, 1 plain.
render_mode cull_disabled;
uniform float night = 0.0;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float h2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	float code = COLOR.a;
	vec3 n = normalize(wnrm);
	float u = abs(n.x) > abs(n.z) ? wpos.z : wpos.x;
	float v = wpos.y;
	float g = texture(mask_tex, vec2(wpos.x + wpos.z, wpos.y * 2.0) * 0.11).r;
	float fine = texture(mask_tex, vec2(u, v) * 0.63).g;
	float near = clamp(1.3 - fwidth(v) * 3.0, 0.0, 1.0);   // patterns fade before they can shimmer
	float glass = 1.0 - step(0.125, code);
	vec3 col = COLOR.rgb * (0.80 + 0.40 * g);
	float rough = 0.86;
	if (code > 0.125 && code < 0.375) {
		float cu = (abs(n.y) > 0.7 ? wpos.x + wpos.z * 0.02 : u) / 0.34;
		float line = step(fract(cu), 0.07);
		col *= mix(1.0, (0.78 + 0.42 * h2(vec2(floor(cu), 3.0))) * (1.0 - 0.45 * line) * (0.85 + 0.3 * fine), near);
	} else if (code >= 0.375 && code < 0.625) {
		float row = v / 0.46;
		float cu = u / 0.52 + 0.5 * mod(floor(row), 2.0);
		float lap = fract(row);
		float gap = step(fract(cu), 0.08);
		col *= mix(1.0, (0.62 + 0.6 * lap) * (0.86 + 0.28 * h2(vec2(floor(cu), floor(row)))) * (1.0 - 0.3 * gap), near);
		rough = 0.6;
	} else if (code >= 0.625 && code < 0.875) {
		float row = floor(v / 0.8);
		float cu = u / 1.6 + 0.5 * mod(row, 2.0);
		vec2 f = vec2(fract(cu), fract(v / 0.8));
		float mortar = max(step(f.x, 0.045), step(f.y, 0.09));
		float block = (0.80 + 0.36 * h2(vec2(floor(cu), row))) * (1.0 - 0.38 * mortar) + 0.14 * step(0.86, f.y);
		col *= mix(1.0, block * (0.88 + 0.24 * fine), near);
		col = mix(col, col * vec3(0.72, 0.86, 0.62), smoothstep(0.62, 0.9, g) * 0.45);   // moss and weathering
	}
	ALBEDO = mix(col, COLOR.rgb * 0.7, glass);
	ROUGHNESS = mix(rough, 0.25, glass);
	SPECULAR = 0.3;
	float flame = glass * step(COLOR.b * 3.0, COLOR.r);
	EMISSION = mix(vec3(1.0, 0.66, 0.30) * mix(0.3, 2.6, night), COLOR.rgb * (2.6 + 0.7 * sin(TIME * 9.0 + wpos.x * 7.0)), flame) * glass;
}
