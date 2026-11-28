shader_type sky;
// Mars sky for camera tiers Mk II-IV (CB-001 §2): gradient, a bright sun with
// a BLUE halo (Martian sunsets are blue around the sun), a crescent moon and
// faint dust streaks. Mk I keeps the procedural sky. Owner: A.
// MarsEnvironment sets sun_dir (towards the sun) from its DirectionalLight3D.

uniform vec3 zenith : source_color = vec3(0.220, 0.149, 0.239);   // #38263D
uniform vec3 horizon : source_color = vec3(0.878, 0.549, 0.380);  // #E08C61
uniform vec3 ground : source_color = vec3(0.847, 0.604, 0.486);   // the depth fog colour
uniform float gradient_power = 3.0;
uniform vec3 sun_dir = vec3(0.0, 0.19, -0.98);
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.82);
uniform float sun_size = 0.012;        // radians (~0.7 deg)
uniform float sun_energy = 3.5;        // HDR, so glow blooms it
uniform vec3 halo_color : source_color = vec3(0.451, 0.651, 1.0); // #73A6FF
uniform float halo_size = 0.13;        // radians
uniform float halo_strength = 1.4;
uniform float glare_size = 0.45;       // wide warm glare
uniform float glare_strength = 0.18;
uniform vec3 moon_dir = vec3(0.55, 0.21, -0.81);  // upper right, clear of the link block (issue #66)
uniform vec3 moon_color : source_color = vec3(0.93, 0.88, 0.82);
uniform float moon_size = 0.045;
uniform float dust_strength = 0.06;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	// Gradient: horizon colour hugging the horizon, zenith overhead.
	float up = clamp(h, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, 1.0 - pow(1.0 - up, gradient_power));
	if (h < 0.0) {
		col = mix(horizon, ground, clamp(-h * 8.0, 0.0, 1.0));
	}

	// Faint dust streaks: stretched noise bands in the lower sky.
	float az = atan(d.x, d.z);
	float band = noise(vec2(az * 3.0, h * 38.0)) * noise(vec2(az * 9.0 + 4.0, h * 90.0));
	float dust_zone = smoothstep(0.0, 0.04, h) * (1.0 - smoothstep(0.12, 0.35, h));
	col = mix(col, horizon * 1.08, band * dust_zone * dust_strength * 4.0);

	// Crescent moon: a disc minus an offset disc, behind the gradient haze.
	vec3 m = normalize(moon_dir);
	float md = acos(clamp(dot(d, m), -1.0, 1.0));
	vec3 side = normalize(cross(m, vec3(0.0, 1.0, 0.0)));
	vec3 shadow_dir = normalize(m + side * moon_size * 0.55);
	float sd = acos(clamp(dot(d, shadow_dir), -1.0, 1.0));
	float lit = smoothstep(moon_size, moon_size * 0.85, md) * smoothstep(moon_size * 0.85, moon_size, sd);
	col = mix(col, moon_color, lit * 0.55 * smoothstep(0.02, 0.1, h));

	// Sun: HDR disc, blue halo close in, wide warm glare.
	vec3 s = normalize(sun_dir);
	float a = acos(clamp(dot(d, s), -1.0, 1.0));
	// Blend towards the blue (adding it to the bright horizon only greys it).
	vec3 deep_blue = halo_color * vec3(0.75, 0.9, 1.1);  // pre-saturated so ACES leaves it blue
	col = mix(col, deep_blue, clamp(halo_strength * exp(-a / halo_size), 0.0, 0.85));
	col += sun_color * glare_strength * exp(-a / glare_size);
	col = mix(col, sun_color * sun_energy, smoothstep(sun_size, sun_size * 0.7, a));
	COLOR = col;
}
