shader_type spatial;
// Vertex-coloured conifer foliage that sways gently in the wind (visual only - colliders never move).
uniform float wind = 0.07;
uniform float height_ref = 7.0;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;                       // instance origin: gives every tree its own phase
	float k = clamp(VERTEX.y / height_ref, 0.0, 1.0);   // trunk base stays put, the crown moves most
	k *= k;
	float ph = TIME * 1.25 + o.x * 0.13 + o.z * 0.11;
	float sway = sin(ph) + 0.4 * sin(ph * 2.3 + 1.7);
	VERTEX.x += sway * wind * k;
	VERTEX.z += sway * wind * 0.6 * k;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
