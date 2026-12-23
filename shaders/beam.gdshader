shader_type spatial;
// Soft volumetric-looking light shaft (additive cone, fades towards the floor and at the silhouette).
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec3 tint : source_color = vec3(1.0, 0.92, 0.8);
uniform float intensity = 0.16;

void fragment() {
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float along = 1.0 - UV.y;      // UV.y = 0 at the top of the cylinder
	ALBEDO = tint * intensity * f * f * (0.25 + along);
	ALPHA = intensity * f * f * (0.25 + along);
}
