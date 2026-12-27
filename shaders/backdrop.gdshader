shader_type spatial;
// Distant ranges and cones: sun-lit facets, rock grain, its own aerial perspective (so peaks stay readable),
// and glowing lava where vertex alpha is low.
render_mode unshaded, fog_disabled, cull_disabled;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.4);
uniform vec4 sun_col : source_color = vec4(1.0);
uniform vec4 haze : source_color = vec4(0.7, 0.8, 0.9, 1.0);
uniform vec4 shade : source_color = vec4(0.25, 0.32, 0.5, 1.0);
uniform float haze_amt = 0.6;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec4 m = texture(mask_tex, vec2(wp.x + wp.z, wp.y * 2.0) * 0.0042);
	vec4 m2 = texture(mask_tex, wp.xz * 0.0071);
	vec3 n = normalize(wn);
	if (dot(n, CAMERA_POSITION_WORLD - wp) < 0.0) { n = -n; }   // normals always face the viewer
	float l = max(dot(n, normalize(sun_dir)), 0.0);
	vec3 base = COLOR.rgb * (0.72 + 0.56 * m.r) * (0.85 + 0.30 * m2.g);
	vec3 col = base * (shade.rgb * 0.50 + sun_col.rgb * l * 0.72);
	float low = 1.0 - smoothstep(0.0, 210.0, wp.y);
	float h = clamp(haze_amt * (0.45 + 0.75 * low), 0.0, 0.93);
	col = mix(col, haze.rgb, h);
	float hot = 1.0 - COLOR.a;
	col += vec3(3.6, 0.9, 0.12) * hot * (0.7 + 0.3 * sin(TIME * 2.0 - wp.y * 0.07 + m.r * 9.0));
	ALBEDO = col;
}
