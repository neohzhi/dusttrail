shader_type canvas_item;
// Final grade: speed streaks, soft chromatic fringe, filmic S-curve, shadow/highlight split tint, vignette and fine grain.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float speed = 0.0;
uniform float vignette = 0.38;
uniform float saturation = 1.0;
uniform float contrast = 1.08;
uniform vec3 tint = vec3(1.0);
uniform vec3 shadow_tint = vec3(0.92, 0.97, 1.06);
uniform vec3 high_tint = vec3(1.06, 1.0, 0.92);
uniform float grain = 0.025;
uniform float boost = 0.0;
uniform vec2 sun_uv = vec2(0.5, 0.2);
uniform float sun_amt = 0.0;
uniform vec3 sun_tint = vec3(1.0, 0.85, 0.6);
uniform float sharpen = 0.30;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + TIME) * 43758.5453); }
void fragment() {
	vec2 c = SCREEN_UV - 0.5;
	float r = length(c);
	float blur = speed * smoothstep(0.16, 0.85, r) * 0.06;
	vec3 col;
	float ca = (0.0009 + 0.0035 * speed + 0.004 * boost) * smoothstep(0.1, 0.8, r);
	if (blur > 0.0005) {
		col = vec3(0.0);
		for (int i = 0; i < 6; i++) {
			float t = float(i) / 5.0;
			vec2 uv = 0.5 + c * (1.0 - blur * t);
			col += vec3(texture(screen_tex, uv - c * ca).r, texture(screen_tex, uv).g, texture(screen_tex, uv + c * ca).b);
		}
		col /= 6.0;
	} else {
		col = vec3(texture(screen_tex, SCREEN_UV - c * ca).r, texture(screen_tex, SCREEN_UV).g, texture(screen_tex, SCREEN_UV + c * ca).b);
	}
	// crisper surface detail
	if (blur <= 0.0005) {
		vec2 px = SCREEN_PIXEL_SIZE;
		vec3 around = (texture(screen_tex, SCREEN_UV + vec2(px.x, 0.0)).rgb + texture(screen_tex, SCREEN_UV - vec2(px.x, 0.0)).rgb
			+ texture(screen_tex, SCREEN_UV + vec2(0.0, px.y)).rgb + texture(screen_tex, SCREEN_UV - vec2(0.0, px.y)).rgb) * 0.25;
		col += clamp(col - around, vec3(-0.12), vec3(0.12)) * sharpen;
	}
	// sun shafts: march towards the sun and gather the bright sky that the world does not cover
	if (sun_amt > 0.001) {
		vec2 step_uv = (sun_uv - SCREEN_UV) / 20.0 * 0.9;
		vec2 uv = SCREEN_UV + step_uv * h(SCREEN_UV * 731.0);
		float acc = 0.0, w = 1.0;
		for (int i = 0; i < 20; i++) {
			uv += step_uv;
			acc += smoothstep(0.80, 1.0, dot(texture(screen_tex, clamp(uv, vec2(0.0), vec2(1.0))).rgb, vec3(0.299, 0.587, 0.114))) * w;
			w *= 0.92;
		}
		float reach = 1.0 - smoothstep(0.0, 1.15, length((SCREEN_UV - sun_uv) * vec2(1.7, 1.0)));
		col += sun_tint * (acc / 10.0 * 0.42 + reach * 0.10) * reach * sun_amt;
	}
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l), col, saturation);
	col = (col - 0.5) * contrast + 0.5;
	col = col * mix(shadow_tint, high_tint, smoothstep(0.15, 0.85, l));
	col *= 1.0 - vignette * smoothstep(0.34, 0.95, r);
	col += (h(SCREEN_UV * 900.0) - 0.5) * grain;
	col += vec3(0.05, 0.12, 0.2) * boost * smoothstep(0.25, 0.7, r) * 0.5;
	COLOR = vec4(max(col * tint, 0.0), 1.0);
}
