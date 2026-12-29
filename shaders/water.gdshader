shader_type spatial;
// Water: flowing normal maps, planar reflection, fresnel, refraction of the bed, depth tint from a baked depth map,
// shoreline foam and sun/moon glitter. World position only, so it is identical on every renderer.
render_mode depth_draw_opaque, cull_disabled;
uniform vec4 shallow : source_color = vec4(0.18, 0.55, 0.60, 1.0);
uniform vec4 deep : source_color = vec4(0.02, 0.12, 0.22, 1.0);
uniform vec4 sky_col : source_color = vec4(0.6, 0.75, 0.9, 1.0);
uniform sampler2D depthmap : filter_linear, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D reflection_tex : source_color, filter_linear, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float has_reflection = 0.0;
uniform float clarity = 1.0;
uniform float mirror_base = 0.3;
uniform float wave_k = 0.6;
uniform float extent = 1280.0;
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.4);
uniform vec4 sun_col : source_color = vec4(1.0, 0.9, 0.75, 1.0);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz; float t = TIME;
	float d = texture(depthmap, p / extent + 0.5).r;
	vec2 a = texture(normal_tex, p * 0.045 + vec2(t * 0.012, t * 0.008)).xy * 2.0 - 1.0;
	vec2 b = texture(normal_tex, p * 0.13 - vec2(t * 0.022, -t * 0.015)).xy * 2.0 - 1.0;
	float calm = 0.35 + 0.65 * smoothstep(0.0, 2.0, d);
	vec2 fine = texture(normal_tex, p * 0.41 + vec2(-t * 0.05, t * 0.035)).xy * 2.0 - 1.0;
	vec2 swell = vec2(cos(p.x * 0.11 + p.y * 0.05 + t * 0.9), cos(p.y * 0.13 - p.x * 0.04 + t * 0.7)) * 0.045;
	vec2 wave = (a * 0.30 + b * 0.18 + fine * 0.07 + swell) * calm * wave_k;
	vec3 n = normalize(vec3(wave.x, 1.0, wave.y));
	vec3 nv = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(nv, VIEW), 0.0, 1.0), 5.0);
	float depth_t = 1.0 - exp(-max(d, 0.0) * 0.55);
	vec3 body = mix(shallow.rgb, deep.rgb, depth_t);
	// refraction: the lake bed (with its caustics) seen through shallow water
	vec3 bed = texture(screen_tex, SCREEN_UV + wave * 0.035).rgb;
	float see = exp(-max(d, 0.0) * 0.75 / max(clarity, 0.05)) * (1.0 - fres);
	vec3 refr = mix(body, bed * mix(vec3(1.0), shallow.rgb * 1.6, clamp(d * 0.6, 0.0, 1.0)), see);
	vec3 refl = sky_col.rgb;
	if (has_reflection > 0.5) {
		vec2 ruv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + wave * vec2(0.05, 0.09);
		refl = texture(reflection_tex, clamp(ruv, vec2(0.002), vec2(0.998))).rgb;
	}
	float mirror = clamp(fres * 1.5 + mirror_base, 0.0, 0.95);
	// foam
	float wob = 0.14 * sin(t * 1.1 + p.x * 0.7 + p.y * 0.5) + (texture(mask_tex, p * 0.12 + t * 0.02).r - 0.5) * 0.5;
	float foam = smoothstep(0.50, 0.0, d + wob) * step(0.0, d + 0.2);
	foam += smoothstep(0.10, 0.0, abs(d - 0.85 - 0.30 * sin(t * 0.8 + p.x * 0.3))) * 0.3 * step(0.0, d);
	foam *= smoothstep(0.35, 0.75, texture(mask_tex, p * 0.31 - t * 0.03).g + 0.25);
	ALBEDO = vec3(0.0);
	ALBEDO = mix(vec3(0.0), vec3(0.9, 0.95, 1.0), clamp(foam, 0.0, 1.0));
	EMISSION = mix(refr, refl, mirror) * (1.0 - clamp(foam, 0.0, 1.0));
	// sun glitter: thousands of tiny facets catching the light
	vec3 eye = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 gn = normalize(vec3(wave.x + fine.x * 0.22, 1.0, wave.y + fine.y * 0.22));
	float spec = max(dot(reflect(-eye, gn), normalize(sun_dir)), 0.0);
	EMISSION += sun_col.rgb * (pow(spec, 900.0) * 7.0 + pow(spec, 60.0) * 0.16) * (1.0 - clamp(foam, 0.0, 1.0));
	// light through the wave crests in the shallows
	EMISSION += shallow.rgb * max(wave.x + wave.y, 0.0) * 0.35 * (1.0 - depth_t);
	NORMAL = nv;
	ROUGHNESS = mix(0.06, 0.7, clamp(foam, 0.0, 1.0)); SPECULAR = 0.5; METALLIC = 0.0;
	ALPHA = smoothstep(-0.05, 0.22, d);
}
