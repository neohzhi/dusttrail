shader_type spatial;
// Instanced birds / sky lanterns. Birds (mode 0) circle and flap; lanterns (mode 1) rise, sway and wrap around.
render_mode unshaded, cull_disabled;
uniform vec4 col : source_color = vec4(0.05, 0.05, 0.07, 1.0);
uniform float mode = 0.0;
uniform float energy = 1.0;
void vertex() {
	float id = float(INSTANCE_ID);
	float r = fract(sin(id * 12.9898) * 43758.5453);
	if (mode < 0.5) {
		VERTEX.y += abs(VERTEX.x) * sin(TIME * (7.0 + r * 3.0) + id) * 0.6;
		float a = TIME * 0.11 + r * 0.9 + id * 0.02;
		vec3 off = vec3(cos(a) * (60.0 + r * 40.0), r * 16.0 + sin(TIME * 0.5 + id) * 2.0, sin(a) * (60.0 + r * 40.0));
		mat3 turn = mat3(vec3(cos(a), 0.0, sin(a)), vec3(0.0, 1.0, 0.0), vec3(-sin(a), 0.0, cos(a)));
		VERTEX = turn * VERTEX + off;
	} else {
		float up = mod(TIME * (0.9 + r) + r * 90.0, 90.0);
		VERTEX += vec3(sin(TIME * 0.3 + id) * 3.0, up, cos(TIME * 0.23 + id * 1.7) * 3.0);
	}
}
void fragment() { ALBEDO = col.rgb * energy * (mode > 0.5 ? 0.85 + 0.15 * sin(TIME * 5.0 + UV.x * 9.0) : 1.0); }
