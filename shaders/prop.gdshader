shader_type spatial;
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
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
uniform float detail = 1.0;
uniform vec4 rim_col : source_color = vec4(0.6, 0.7, 0.9, 1.0);
uniform float rim = 0.25;
uniform float glow = 0.0;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
	vec3 tw = pow(abs(wnrm), vec3(4.0)); tw /= max(tw.x + tw.y + tw.z, 0.001);
	float sc = 0.16;
	vec4 m = texture(mask_tex, wpos.zy * sc) * tw.x + texture(mask_tex, wpos.xz * sc) * tw.y + texture(mask_tex, wpos.xy * sc) * tw.z;
	base *= mix(1.0, 0.68 + 0.70 * m.r, detail);
	base *= 1.0 - 0.35 * smoothstep(0.30, 0.02, m.a) * detail * 1.0;
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = base * ao;
	AO = mix(1.0, ao, 0.6);
	ROUGHNESS = clamp(rough + (m.b - 0.5) * 0.3, 0.05, 1.0);
	SPECULAR = 0.3;
	EMISSION = rim_col.rgb * base * fres * rim * ao * 2.0 + base * glow * (0.6 + 0.4 * sin(TIME * 1.5 + wpos.x * 0.4));
	BACKLIGHT = base * translucency * is_main;
	vec3 tn = (texture(normal_tex, wpos.zy * 0.3).xyz * tw.x + texture(normal_tex, wpos.xz * 0.3).xyz * tw.y + texture(normal_tex, wpos.xy * 0.3).xyz * tw.z) * 2.0 - 1.0;
	vec3 bn = normalize(wnrm + vec3(tn.x, tn.y * 0.5, -tn.x * tw.x + tn.y * tw.y) * 0.55 * detail);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(bn, 0.0)).xyz, detail * 0.8));
}
