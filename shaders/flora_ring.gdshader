shader_type spatial;
// GPU meadow drawn as fixed world tiles (scripts/flora.gd). Every blade belongs to a world cell, so it never moves;
// it only grows or shrinks smoothly with its distance from the camera. Turning the view changes nothing.
render_mode cull_disabled, specular_disabled;
uniform sampler2D heightmap : filter_linear, repeat_disable;
uniform sampler2D maskmap : filter_linear, repeat_disable;
uniform float world_half = 640.0;
uniform float grid_n = 401.0;
uniform float cell = 0.6;
uniform float radius = 40.0;
uniform float inner = 0.0;
uniform float patchy = 0.0;      // 0 = grass (everywhere it may grow), 1 = flowers (meadow patches only)
uniform float patch_shift = 0.0; // gives each flower kind its own patches
uniform float patch_min = 0.35;
uniform vec3 cam_pos = vec3(0.0);
uniform vec3 push_pos = vec3(0.0, -1000.0, 0.0);
uniform vec4 col_lo : source_color = vec4(0.2, 0.5, 0.15, 1.0);
uniform vec4 col_hi : source_color = vec4(0.5, 0.75, 0.2, 1.0);
uniform vec4 col_tip : source_color = vec4(0.8, 0.9, 0.35, 1.0);
uniform vec4 petal : source_color = vec4(1.0, 0.85, 0.2, 1.0);
uniform float glow = 0.0;
varying vec3 tint;
varying float is_petal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec2 origin = MODEL_MATRIX[3].xz;
	vec2 c = floor(origin / cell + 0.5) + INSTANCE_CUSTOM.xy;
	float h1 = hash12(c), h2 = hash12(c + 17.3), h3 = hash12(c + 41.7), h4 = hash12(c + 93.1);
	vec2 wp = (c + vec2(h1, h2)) * cell;
	vec2 uv = (wp + world_half) / (world_half * 2.0) * ((grid_n - 1.0) / grid_n) + 0.5 / grid_n;
	vec4 m = textureLod(maskmap, uv, 0.0);
	float d = length(wp - cam_pos.xz);
	float jd = d + (h2 - 0.5) * 7.0;    // each blade has its own fade distance: no visible edge, no popping
	float fade = 1.0 - smoothstep(radius * 0.74, radius, jd);
	if (inner > 0.0) { fade *= smoothstep(inner * 0.74, inner, jd); }
	float grow = step(h3, m.r * 1.02) * step(0.02, m.r);
	if (patchy > 0.5) {
		float field = vnoise(wp * 0.055 + patch_shift) * 0.7 + vnoise(wp * 0.19 + patch_shift * 3.0) * 0.3;
		grow *= step(patch_min + h4 * 0.12, field + m.b * 0.22);
	}
	float s = fade * grow * mix(0.72, 1.30, h4);
	if (s <= 0.02) {
		VERTEX = vec3(0.0, -2000.0, 0.0);
	} else {
		float a = h1 * 6.2831;
		mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec3 v = VERTEX * s;
		v.xz = r * v.xz;
		v.xz *= 1.0 + smoothstep(12.0, 45.0, d) * 0.7 * (1.0 - patchy);   // wider far blades do not shimmer
		float bend = UV.y * UV.y;
		float gust = sin(TIME * 1.6 + wp.x * 0.23 + wp.y * 0.17) + 0.5 * sin(TIME * 2.9 + wp.x * 0.61);
		v.xz += vec2(0.8, 0.55) * gust * 0.085 * bend * s * (1.0 - smoothstep(30.0, 70.0, d) * 0.8);
		vec2 away = wp - push_pos.xz;
		float near_truck = (1.0 - smoothstep(1.2, 3.4, length(away)));
		v.xz += normalize(away + vec2(0.0001)) * near_truck * 0.7 * bend;
		v.y *= 1.0 - near_truck * 0.55;
		float y = textureLod(heightmap, uv, 0.0).r - 0.05;
		VERTEX = vec3(wp.x - origin.x, y, wp.y - origin.y) + v;
		NORMAL = normalize(vec3(r * NORMAL.xz * 0.35, 1.0).xzy);
	}
	// same broad colour drift as the ground underneath (terrain.gdshader meadow_tone)
	float broad = vnoise(wp * 0.021);
	float fine = vnoise(wp * 0.11);
	vec3 tone = mix(col_lo.rgb, col_hi.rgb, smoothstep(0.30, 0.72, broad));
	tone = mix(tone, col_tip.rgb, smoothstep(0.62, 0.90, fine) * 0.45);
	is_petal = step(0.5, COLOR.a);
	vec3 blade = mix(tone * 0.62, mix(tone, col_tip.rgb, 0.55) * 1.08, smoothstep(0.0, 1.0, UV.y));
	tint = mix(blade, petal.rgb * COLOR.r * (0.88 + 0.24 * h2), is_petal);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.75 + NORMAL * (FRONT_FACING ? 0.25 : -0.25));
	ALBEDO = tint;
	ROUGHNESS = 1.0;
	BACKLIGHT = tint * 0.45;
	EMISSION = petal.rgb * glow * is_petal * (0.8 + 0.2 * sin(TIME * 1.3));
}
