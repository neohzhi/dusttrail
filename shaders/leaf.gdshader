shader_type spatial;
render_mode cull_disabled;
// Blender-baked props: vertex colour R = AO, G = top mask (moss / snow / sand), B = tone variation, A = main surface (1) / bark (0).
// One shader recolours every rock, tree and cactus per map, and optionally sways foliage in the wind.
uniform vec3 col_lo : source_color = vec3(0.30, 0.28, 0.26);
uniform vec3 col_hi : source_color = vec3(0.60, 0.57, 0.52);
uniform vec3 col_top : source_color = vec3(0.50, 0.62, 0.36);
uniform vec3 col_alt : source_color = vec3(0.22, 0.15, 0.10);
uniform vec3 col_alt2 : source_color = vec3(0.86, 0.85, 0.80);   // light bark (birch) and blossoms
uniform vec3 col_flower : source_color = vec3(0.95, 0.55, 0.70);
uniform float translucency = 0.0;
uniform float top_amt = 0.8;
uniform float ao_k = 1.0;
uniform float rough = 0.92;
uniform float wind = 0.0;
uniform float height_ref = 7.0;

void vertex() {
	if (wind > 0.0) {
		vec3 o = MODEL_MATRIX[3].xyz;
		float k = clamp(VERTEX.y / height_ref, 0.0, 1.0);
		k *= k * step(0.75, COLOR.a);   // bark (A < 0.75) stays put
		float ph = TIME * 1.25 + o.x * 0.13 + o.z * 0.11;
		float sway = sin(ph) + 0.4 * sin(ph * 2.3 + 1.7);
		VERTEX.x += sway * wind * k;
		VERTEX.z += sway * wind * 0.6 * k;
	}
}

void fragment() {
	float ao = mix(1.0, COLOR.r, ao_k);
	vec3 main_c = mix(col_lo, col_hi, COLOR.b);
	float is_main = step(0.75, COLOR.a);
	float is_light = step(0.25, COLOR.a) * (1.0 - is_main);
	vec3 alt_c = mix(col_alt * (0.7 + 0.6 * COLOR.b), col_alt2 * (0.25 + 0.75 * (1.0 - COLOR.b)), is_light);
	vec3 base = mix(alt_c, main_c, is_main);
	base = mix(base, col_top, clamp(COLOR.g * top_amt, 0.0, 1.0));
	ALBEDO = base * ao;
	BACKLIGHT = base * translucency * is_main;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
