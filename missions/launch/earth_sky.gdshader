shader_type sky;
// Earth dawn over the pad (CB-002 §1.2): blue zenith to a warm horizon, the sun
// just up, thin cloud streaks. No TIME, so the radiance is computed once.

uniform vec3 zenith : source_color = vec3(0.05, 0.09, 0.20);
uniform vec3 mid : source_color = vec3(0.24, 0.33, 0.55);
uniform vec3 horizon : source_color = vec3(0.95, 0.60, 0.42);
uniform vec3 sun_glow : source_color = vec3(1.0, 0.70, 0.42);
uniform vec3 ground : source_color = vec3(0.10, 0.08, 0.09);
uniform vec3 sun_dir = vec3(0.6, 0.1, -0.8);
uniform sampler2D clouds : repeat_enable, filter_linear;

void sky() {
	float h = EYEDIR.y;
	vec3 c = mix(horizon, mid, smoothstep(0.0, 0.22, h));
	c = mix(c, zenith, smoothstep(0.16, 0.75, h));
	float s = max(dot(EYEDIR, normalize(sun_dir)), 0.0);
	c += sun_glow * pow(s, 6.0) * 0.55 * (1.0 - smoothstep(0.0, 0.45, h));
	c += sun_glow * pow(s, 1400.0) * 9.0;
	// Cloud streaks low over the horizon, lit pink and gold on the sun side.
	vec2 uv = EYEDIR.xz / (abs(h) + 0.12);
	float n = texture(clouds, uv * vec2(0.05, 0.16)).r * 0.75
			+ texture(clouds, uv * vec2(0.13, 0.41)).r * 0.25;
	float band = smoothstep(0.015, 0.07, h) * (1.0 - smoothstep(0.18, 0.5, h));
	vec3 lit = mix(vec3(0.34, 0.25, 0.37), vec3(1.0, 0.60, 0.40), pow(s, 1.5));
	c = mix(c, lit, smoothstep(0.52, 0.78, n) * band * 0.8);
	if (h < 0.0) {
		c = mix(horizon * 0.75, ground, smoothstep(0.0, -0.05, h));
	}
	COLOR = c;
}
