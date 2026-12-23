shader_type spatial;
render_mode cull_disabled;
uniform float wind = 0.2;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.6 + wp.x * 0.8 + wp.z * 0.55) + 0.5 * sin(TIME * 3.2 + wp.x * 2.1);
	float k = 1.0 - UV.y;
	VERTEX.x += sway * wind * k * k;
	VERTEX.z += sway * wind * 0.6 * k * k;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85; SPECULAR = 0.1;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
