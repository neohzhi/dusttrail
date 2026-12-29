shader_type spatial;
// Painterly trees (art_src/props_flora.py): alpha-cut leaf cards with crown-shaped normals, a colour ramp
// from shaded core to sunlit top, light through the leaves, and wind.
// COLOR: R occlusion, G height in the crown, B tone per clump, A 1 = leaf / 0 = bark.
render_mode cull_disabled;
uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 col_lo : source_color = vec4(0.18, 0.42, 0.14, 1.0);
uniform vec4 col_hi : source_color = vec4(0.42, 0.66, 0.2, 1.0);
uniform vec4 col_tip : source_color = vec4(0.72, 0.85, 0.31, 1.0);
uniform vec4 bark : source_color = vec4(0.35, 0.24, 0.16, 1.0);
uniform float snow = 0.0;
uniform float wind = 0.07;
varying float up_n;
varying vec3 vp;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float k = step(0.5, COLOR.a) * clamp(VERTEX.y * 0.14, 0.0, 1.0);
	float ph = TIME * 1.2 + o.x * 0.13 + o.z * 0.11;
	VERTEX.x += (sin(ph) + 0.4 * sin(ph * 2.3 + 1.7)) * wind * k;
	VERTEX.z += sin(ph * 0.8 + 2.0) * wind * 0.7 * k;
	VERTEX.y += sin(TIME * 2.7 + VERTEX.x * 3.1 + VERTEX.z * 2.3) * 0.03 * k;
	vp = VERTEX;
	up_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	vec4 t = texture(atlas, UV);
	float leaf = step(0.5, COLOR.a);
	vec2 dx = dFdx(UV * 1024.0), dy = dFdy(UV * 1024.0);
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	ALPHA = mix(1.0, t.a * (1.0 + mip * 0.3), leaf);   // far mips keep their coverage
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	vec3 crown = mix(col_lo.rgb, col_hi.rgb, smoothstep(0.08, 0.72, COLOR.g + (COLOR.b - 0.5) * 0.5));
	crown = mix(crown, col_tip.rgb, smoothstep(0.62, 1.0, COLOR.g + (COLOR.b - 0.5) * 0.4) * 0.75);
	float grain = sin((vp.x * 23.0 + vp.z * 19.0) + sin(vp.y * 2.3) * 2.0) * 0.5 + sin(vp.x * 51.0 - vp.z * 43.0 + vp.y * 3.0) * 0.5;
	vec3 col = mix(bark.rgb * (0.75 + 0.5 * COLOR.b) * (0.82 + 0.3 * grain), crown * (0.45 + 0.85 * t.r), leaf);
	col = mix(col, vec3(0.90, 0.94, 1.0), snow * leaf * smoothstep(0.25, 0.75, up_n + t.r * 0.4 - 0.35));
	if (!FRONT_FACING) { NORMAL = -NORMAL; }   // both sides of a card share the crown's outward normal
	ALBEDO = col * mix(0.5, 1.0, COLOR.r);
	AO = COLOR.r;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	BACKLIGHT = col * 0.6 * leaf;
}
