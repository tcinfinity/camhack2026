shader_type spatial;
// The energy shield's forcefield around the rover: clear face-on, bright at the
// rim (fresnel), with a slow pulse and faint bands travelling up it.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.37, 0.85, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;  // fade-in
uniform float rim_power = 2.6;
uniform float pulse_period_s = 3.2;

varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, rim_power);
	float pulse = 0.85 + 0.15 * sin(TIME * TAU / pulse_period_s);
	float band = smoothstep(0.92, 1.0, sin(height * 14.0 - TIME * 1.6));
	float back = FRONT_FACING ? 1.0 : 0.35;
	ALBEDO = tint * (1.0 + 1.8 * rim);  // over 1 at the rim, so it glows
	ALPHA = clamp((0.04 + 0.8 * rim + 0.07 * band) * pulse * back, 0.0, 1.0) * strength;
}
