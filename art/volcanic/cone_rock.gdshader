shader_type spatial;
// A cone's basalt flank (VolcanicCone): black rock that glows red-hot towards
// the crater rim, with a few glowing seams near the top. Lit, so the sun and
// the crater's light still shape it.
render_mode cull_disabled;

uniform vec3 rock : source_color = vec3(0.08, 0.05, 0.05);
uniform vec3 warm : source_color = vec3(1.0, 0.33, 0.07);
uniform float height = 20.0;
uniform float energy = 2.9;         // LavaFX, per graphics quality
uniform float core = 1.0;
uniform int detail = 2;

varying float up;
varying vec3 local;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	up = VERTEX.y / max(height, 0.01);
	local = VERTEX;
}

void fragment() {
	float grain = noise(local.xz * 0.9 + local.y * 0.4) * 0.6 + noise(local.xz * 3.1 - local.y) * 0.4;
	ALBEDO = rock * (0.7 + 0.6 * grain);
	ROUGHNESS = 0.9;
	float gain = energy / 2.9;
	float rim = smoothstep(0.72, 1.0, up);
	vec3 red = vec3(warm.r, warm.g * 0.4, warm.b * 0.25);
	vec3 glow = red * rim * rim * (0.5 + 0.5 * grain) * 0.9 * gain;
	if (detail >= 1) {
		// seams of lava showing through near the top
		float a = atan(local.z, local.x);
		float seam = 1.0 - smoothstep(0.0, 0.08, abs(noise(vec2(a * 3.0, up * 4.0)) - 0.5));
		glow += warm * seam * smoothstep(0.55, 0.95, up) * 0.9 * gain;
	}
	EMISSION = glow;
}
