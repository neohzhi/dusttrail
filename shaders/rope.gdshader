shader_type spatial;
// Winch line: three twisted strands with a soft sheen. UV.x = metres along the line, UV.y = 0..1 around it.
uniform vec3 rope_col : source_color = vec3(0.42, 0.44, 0.48);
uniform vec3 energy_col : source_color = vec3(0.1, 0.85, 1.0);
uniform float metal = 0.75;
uniform float energy = 0.0;      // tier 5: pulses running towards the hook

void fragment() {
	float s = sin((UV.x * 4.5 + UV.y * 3.0) * TAU);
	float strand = smoothstep(-0.7, 0.7, s);
	ALBEDO = rope_col * (0.35 + 0.80 * strand);
	METALLIC = metal;
	ROUGHNESS = mix(0.65, 0.35, metal);
	float pulse = smoothstep(0.82, 1.0, sin(UV.x * 1.4 - TIME * 14.0));
	EMISSION = energy_col * pulse * energy * 2.5 + rope_col * 0.05;
}
