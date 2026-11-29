shader_type spatial;
// The rocky lip of a lava crack (art/lava_crack.gd): dark rock glowing red-hot
// towards the lava in the middle (UV.x 0..1 across, UV.y metres along).
render_mode cull_disabled;

uniform vec3 rock : source_color = vec3(0.16, 0.07, 0.04);
uniform vec3 warm : source_color = vec3(1.0, 0.33, 0.07);
uniform float energy = 2.9;         // LavaFX, per graphics quality
uniform float core = 1.0;
uniform int detail = 2;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float off = abs(UV.x - 0.5) * 2.0;
	float n = noise(vec2(UV.x * 9.0, UV.y * 5.0));
	float near = 1.0 - smoothstep(0.25, 0.95, off + (n - 0.5) * 0.3);
	float flicker = 0.85 + 0.15 * sin(TIME * 3.1 + UV.y * 2.3);
	ALBEDO = rock * (0.6 + 0.6 * n);
	ROUGHNESS = 0.9;
	vec3 red = vec3(warm.r, warm.g * 0.42, warm.b * 0.25);
	EMISSION = red * near * near * 0.75 * (energy / 2.9) * flicker;
}
