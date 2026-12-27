shader_type spatial;
// Spinning, bobbing gold coin (used with a MultiMesh: every coin spins out of phase).
render_mode cull_disabled;
uniform vec4 gold : source_color = vec4(1.0, 0.72, 0.12, 1.0);

varying float v_rim;

void vertex() {
	float ph = MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.53;
	float a = TIME * 3.2 + ph;
	float c = cos(a);
	float s = sin(a);
	vec3 v = VERTEX;
	VERTEX = vec3(v.x * c - v.z * s, v.y + sin(TIME * 2.4 + ph) * 0.12, v.x * s + v.z * c);
	NORMAL = vec3(NORMAL.x * c - NORMAL.z * s, NORMAL.y, NORMAL.x * s + NORMAL.z * c);
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	float pulse = 0.85 + 0.15 * sin(TIME * 5.0 + MODEL_MATRIX[3].x * 0.2);
	ALBEDO = gold.rgb * 0.8;
	METALLIC = 1.0;
	ROUGHNESS = 0.18;
	EMISSION = mix(gold.rgb, vec3(1.0, 0.95, 0.7), rim) * (0.28 + rim * 1.7) * pulse;
}
