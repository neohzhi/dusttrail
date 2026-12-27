shader_type spatial;
// Hot-air balloon envelope: coloured gores, soft translucency, rim light and a warm burner glow from below.
uniform vec4 col_a : source_color = vec4(0.95, 0.25, 0.12, 1.0);
uniform vec4 col_b : source_color = vec4(0.98, 0.86, 0.55, 1.0);
uniform float burner = 0.25;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float ang = atan(lp.z, lp.x);
	float gore = step(0.0, sin(ang * 8.0));
	vec3 c = mix(col_a.rgb, col_b.rgb, gore);
	c = mix(c, col_b.rgb, smoothstep(0.55, 0.0, abs(lp.y - 7.4)));
	c *= 0.88 + 0.12 * smoothstep(0.0, 0.25, abs(sin(ang * 8.0)));
	ALBEDO = c; ROUGHNESS = 0.55;
	BACKLIGHT = c * 0.6;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = c * fres * 0.35 + vec3(1.0, 0.45, 0.10) * burner * smoothstep(9.0, 0.0, lp.y) * (0.75 + 0.25 * sin(TIME * 7.0));
}
