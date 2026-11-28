shader_type sky;
// Mars sky: horizon-to-zenith gradient with a light haze band at the horizon.
// Local stand-in until fx/MarsEnvironment (Worker A) lands.

uniform vec3 top_color : source_color = vec3(0.306, 0.188, 0.251);
uniform vec3 horizon_color : source_color = vec3(0.886, 0.651, 0.518);
uniform vec3 haze_color : source_color = vec3(0.93, 0.76, 0.64);
uniform float top_at = 0.36;      // sin(elevation) where the top colour is reached
uniform float haze_width = 0.05;

void sky() {
	vec3 c = mix(horizon_color, top_color, smoothstep(0.02, top_at, EYEDIR.y));
	COLOR = mix(haze_color, c, smoothstep(0.0, haze_width, abs(EYEDIR.y)));
}
