shader_type spatial;
// Distant ranges and cones: sun-lit slopes, forest speckle, craggy snow, glowing lava where vertex alpha is low,
// and aerial perspective that fades into the exact sky gradient behind them (no flat grey band).
render_mode unshaded, fog_disabled, cull_disabled;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.4);
uniform vec4 sun_col : source_color = vec4(1.0);
uniform vec4 mid_col : source_color = vec4(0.4, 0.6, 0.9, 1.0);
uniform vec4 hor_col : source_color = vec4(0.7, 0.8, 0.9, 1.0);
uniform vec4 shade : source_color = vec4(0.25, 0.32, 0.5, 1.0);
uniform vec4 snow_col : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform float snow_line = 100000.0;
uniform float haze_amt = 0.45;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec4 m = texture(mask_tex, vec2(wp.x + wp.z, wp.y * 2.0) * 0.0031);
	vec4 m2 = texture(mask_tex, vec2(wp.x - wp.z, wp.y * 0.7) * 0.0117);
	vec3 n = normalize(wn);
	if (dot(n, CAMERA_POSITION_WORLD - wp) < 0.0) { n = -n; }   // normals always face the viewer
	vec3 sd = normalize(sun_dir);
	vec3 base = COLOR.rgb * (0.70 + 0.55 * m.r) * (0.82 + 0.36 * m2.g);
	float snow = smoothstep(snow_line - 9.0, snow_line + 9.0, wp.y + (m.r - 0.5) * 80.0 + (m2.g - 0.5) * 55.0);
	snow *= smoothstep(0.22, 0.55, n.y + (m2.r - 0.5) * 0.55);
	base = mix(base, snow_col.rgb, snow);
	float l = clamp((dot(n, sd) + 0.25) / 1.25, 0.0, 1.0);
	vec3 col = base * (shade.rgb * 0.55 + sun_col.rgb * l * 0.95);
	vec3 vd = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 sky = mix(hor_col.rgb, mid_col.rgb, smoothstep(0.0, 0.20, max(vd.y, 0.0)));
	float toward = max(dot(normalize(vd.xz + vec2(0.00001)), normalize(sd.xz + vec2(0.00001))), 0.0);
	sky = mix(sky, sun_col.rgb, pow(toward, 4.0) * exp(-abs(vd.y) * 6.0) * 0.38);
	float low = 1.0 - smoothstep(-10.0, 110.0, wp.y);
	float far = smoothstep(750.0, 1300.0, length(wp.xz));
	col = mix(col, sky, clamp(haze_amt * (0.55 + 0.35 * far) + low * 0.42, 0.0, 0.94));
	float hot = 1.0 - COLOR.a;
	col += vec3(3.6, 0.9, 0.12) * hot * (0.7 + 0.3 * sin(TIME * 2.0 - wp.y * 0.07 + m.r * 9.0));
	ALBEDO = col;
}
