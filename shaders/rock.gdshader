shader_type spatial;
// Layered cliff rock for boulders, arches and mesas: sedimentary bands, cracks, bumpy normals, and moss /
// snow / dust settling on whatever faces the sky. Vertex colour: R = AO, G = top mask, B = tone.
uniform vec3 col_lo : source_color = vec3(0.30, 0.28, 0.26);
uniform vec3 col_hi : source_color = vec3(0.60, 0.57, 0.52);
uniform vec3 col_top : source_color = vec3(0.50, 0.62, 0.36);
uniform vec3 moss_col : source_color = vec3(0.30, 0.55, 0.18);
uniform float moss_amt = 0.9;
uniform float top_amt = 0.8;
uniform float ao_k = 1.0;
uniform float rough = 0.9;
uniform float glow = 0.0;
uniform float detail = 1.0;
uniform float rim = 0.2;
uniform vec4 rim_col : source_color = vec4(0.6, 0.7, 0.9, 1.0);
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec4 tri(vec3 p, vec3 w) {
	return texture(mask_tex, p.zy) * w.x + texture(mask_tex, p.xz) * w.y + texture(mask_tex, p.xy) * w.z;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec4 big = tri(wpos * 0.055, w);
	vec4 fine = tri(wpos * 0.27, w);
	float ledge = wpos.y * 0.95 + big.r * 4.5 + big.g * 2.0;
	float strata = 0.5 + 0.32 * sin(ledge * 1.9) + 0.18 * sin(ledge * 4.7 + 1.3);
	vec3 base = mix(col_lo, col_hi, clamp(COLOR.b * 0.35 + big.r * 1.1 - 0.15, 0.0, 1.0));
	base *= mix(1.0, 0.68 + 0.62 * strata, detail);
	base = mix(base, base * vec3(1.18, 0.96, 0.80), smoothstep(0.55, 0.85, big.g));   // rusty streaks
	float crack = smoothstep(0.16, 0.0, big.a) * 0.8 + smoothstep(0.10, 0.0, fine.a) * 0.45;
	base *= 1.0 - 0.55 * clamp(crack, 0.0, 1.0) * detail;
	base *= 0.72 + 0.56 * fine.r;
	base = mix(base, col_top, clamp(COLOR.g * top_amt * 0.6, 0.0, 1.0));
	float moss = smoothstep(0.52, 0.82, n.y + (fine.r - 0.5) * 0.7 + (big.g - 0.5) * 0.4) * moss_amt;
	base = mix(base, moss_col * (0.65 + 0.7 * fine.g), moss);

	// bumps: detail normals from three sides, plus a lip on every ledge
	vec2 nx = texture(normal_tex, wpos.zy * 0.19).xy * 2.0 - 1.0;
	vec2 ny = texture(normal_tex, wpos.xz * 0.19).xy * 2.0 - 1.0;
	vec2 nz = texture(normal_tex, wpos.xy * 0.19).xy * 2.0 - 1.0;
	vec3 d = vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z;
	vec3 nw = normalize(n + d * 1.15 * detail + vec3(0.0, cos(ledge * 1.9) * 0.28 * (1.0 - moss) * detail, 0.0));
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	NORMAL = (VIEW_MATRIX * vec4(nw, 0.0)).xyz;
	float ao = mix(1.0, COLOR.r, ao_k);
	ALBEDO = base * ao;
	AO = mix(1.0, ao, 0.6);
	ROUGHNESS = clamp(mix(rough, 1.0, moss), 0.05, 1.0);
	SPECULAR = 0.25;
	EMISSION = rim_col.rgb * base * fres * rim * ao * 2.0 + base * glow * (0.6 + 0.4 * sin(TIME * 1.5 + wpos.x * 0.4));
}
