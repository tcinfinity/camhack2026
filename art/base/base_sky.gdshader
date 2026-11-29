shader_type sky;
// Sunset behind the base: low sun with a blue halo (CB-003 §1.1, image 11).

uniform vec3 horizon : source_color = vec3(0.86, 0.6, 0.51);
uniform vec3 middle : source_color = vec3(0.69, 0.52, 0.55);
uniform vec3 top : source_color = vec3(0.46, 0.31, 0.37);
uniform vec3 halo : source_color = vec3(0.68, 0.74, 0.98);
uniform vec3 sun_dir = vec3(0.32, 0.12, -0.94);
uniform float brightness = 1.0;

void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 c = mix(horizon, middle, smoothstep(0.02, 0.16, h));
	c = mix(c, top, smoothstep(0.14, 0.45, h));
	float d = max(dot(EYEDIR, normalize(sun_dir)), 0.0);
	c = mix(c, halo, clamp(pow(d, 18.0) * 0.85, 0.0, 1.0));
	c += halo * pow(d, 220.0) * 0.5;
	c += vec3(9.0, 8.5, 8.0) * smoothstep(0.99975, 0.99988, d);
	COLOR = c * brightness;
}
