shader_type spatial;
// Grass blades: rolling wind gusts, colour patches, translucency when back-lit (subsurface) and a soft rim.
render_mode cull_disabled, diffuse_lambert_wrap;
uniform float wind = 0.2;
uniform vec4 rim_col : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform float glow = 0.0;
varying float tip;
varying float patch_v;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * 0.9 + wp.x * 0.11 + wp.z * 0.07) * 0.5 + 0.5;
	float sway = sin(TIME * 1.6 + wp.x * 0.8 + wp.z * 0.55) + 0.5 * sin(TIME * 3.2 + wp.x * 2.1);
	float k = 1.0 - UV.y;
	tip = k;
	patch_v = sin(wp.x * 0.09) * sin(wp.z * 0.11) * 0.5 + 0.5;
	VERTEX.x += (sway * 0.6 + gust * 1.4) * wind * k * k;
	VERTEX.z += sway * wind * 0.6 * k * k;
}
void fragment() {
	vec3 c = COLOR.rgb * mix(vec3(0.85, 0.95, 0.9), vec3(1.18, 1.08, 0.82), patch_v);
	ALBEDO = c * mix(0.55, 1.12, smoothstep(0.0, 0.8, tip));
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.6, tip));
	ROUGHNESS = 0.72; SPECULAR = 0.18;
	BACKLIGHT = c * 0.75 * tip;
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	EMISSION = rim_col.rgb * c * fres * tip * 0.35 + rim_col.rgb * glow * tip * tip;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
