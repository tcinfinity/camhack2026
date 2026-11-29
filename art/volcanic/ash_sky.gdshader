shader_type sky;
// The red-lit ash sky (CB-005): a dim red-orange horizon under rolling smoke,
// a weak sun choked by ash. MarsEnvironment swaps its sky shader for this on
// the lit tiers and keeps setting sun_dir.

uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform vec3 ground : source_color;
uniform vec3 glow : source_color;
uniform vec3 sun_dir = vec3(0.0, 0.19, -0.98);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.13) * 0.3 + noise(p * 4.7) * 0.15;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	float up = clamp(h, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, 1.0 - pow(1.0 - up, 3.5));

	// Smoke on a flat ceiling, so it streams towards the horizon.
	vec2 p = d.xz / (max(h, 0.0) + 0.14);
	float smoke = fbm(p * 1.1 + vec2(TIME * 0.012, TIME * 0.004));
	float thick = smoothstep(0.38, 0.72, smoke) * smoothstep(0.0, 0.1, h);
	vec3 dark = zenith * 0.55;
	// undersides lit by the fires below, strongest low down
	vec3 lit = mix(dark, glow * 0.45, (1.0 - smoothstep(0.03, 0.32, h)) * smoothstep(0.8, 0.45, smoke));
	col = mix(col, lit, thick * 0.92);

	// A band of fire glow hugging the horizon.
	col += glow * 0.3 * exp(-abs(h) / 0.045);

	float a = acos(clamp(dot(d, normalize(sun_dir)), -1.0, 1.0));
	col += glow * (0.55 * exp(-a / 0.09) + 0.1 * exp(-a / 0.5)) * (1.0 - thick * 0.6);
	if (h < 0.0) {
		col = mix(col, ground, clamp(-h * 8.0, 0.0, 1.0));
	}
	COLOR = col;
}
