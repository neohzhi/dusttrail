shader_type spatial;
// Molten lava: drifting black crust plates over an emissive core (blooms through glow).
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depthmap : filter_linear, repeat_disable;
uniform float extent = 1280.0;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wp.xz;
	float d = texture(depthmap, p / extent + 0.5).r;
	vec2 flow = vec2(texture(mask_tex, p * 0.004).r, texture(mask_tex, p * 0.004 + 0.37).r) - 0.5;
	vec4 a = texture(mask_tex, p * 0.020 + flow * 0.6 + vec2(TIME * 0.006, 0.0));
	vec4 b = texture(mask_tex, p * 0.055 - flow + vec2(0.0, TIME * 0.011));
	float crust = smoothstep(0.04, 0.30, a.a) * smoothstep(0.02, 0.22, b.a);
	crust *= smoothstep(0.0, 1.6, d);
	float heat = 0.7 + 0.3 * sin(TIME * 1.7 + a.r * 14.0);
	vec3 hot = mix(vec3(1.0, 0.16, 0.01), vec3(1.0, 0.72, 0.12), smoothstep(0.35, 0.85, b.r));
	ALBEDO = mix(vec3(0.02), vec3(0.07, 0.04, 0.035), crust);
	ROUGHNESS = 0.8;
	EMISSION = hot * heat * mix(1.55, 0.04, crust);
}
