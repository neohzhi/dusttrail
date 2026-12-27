shader_type canvas_item;
// Photo-mode looks, applied on top of the finished frame. 0 natural, 1 vivid, 2 golden film, 3 noir, 4 dream.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform int look = 0;
void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = textureLod(screen_tex, uv, 0.0).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float vig = smoothstep(1.05, 0.35, length(uv - 0.5) * 1.25);
	if (look == 1) {
		c = mix(vec3(l), c, 1.38);
		c = (c - 0.5) * 1.10 + 0.5;
	} else if (look == 2) {
		c = mix(vec3(l), c, 0.92) * vec3(1.10, 1.00, 0.84) + vec3(0.035, 0.015, 0.0);
		c = mix(c, smoothstep(vec3(0.0), vec3(1.0), c), 0.5);
		c += (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.045;
		c *= mix(0.72, 1.0, vig);
	} else if (look == 3) {
		c = vec3(smoothstep(0.04, 0.92, l));
		c *= mix(0.55, 1.0, vig);
	} else if (look == 4) {
		vec3 b = textureLod(screen_tex, uv, 3.0).rgb;
		c = 1.0 - (1.0 - c) * (1.0 - b * 0.42);
		c *= vec3(1.02, 0.98, 1.04);
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
