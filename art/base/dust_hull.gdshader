shader_type spatial;
// Shared building material (CB-003 §8): dust on upward faces and near the
// ground, grime, panel seams. All parameter-driven, in step with the Blender
// `dusty()` material.

uniform vec3 albedo : source_color = vec3(0.78, 0.8, 0.84);
uniform float roughness = 0.45;
uniform float metallic = 0.15;
uniform vec3 dust_colour : source_color = vec3(0.66, 0.42, 0.29);
uniform float dust_amount = 0.6;
uniform float seam_scale = 0.0; // seams per metre; 0 = none
uniform float seam_dark = 0.72;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = noise(world_pos * 1.4) * 0.65 + noise(world_pos * 6.0) * 0.35;
	float up = smoothstep(0.35, 0.98, world_normal.y);
	float low = 1.0 - smoothstep(0.1, 1.5, world_pos.y);
	float dust = clamp((up * 0.65 + low * 0.9) * smoothstep(0.2, 0.8, n) * dust_amount * 1.4, 0.0, 1.0);
	vec3 c = albedo * mix(0.82, 1.04, n);
	if (seam_scale > 0.0) {
		vec3 g = abs(fract(world_pos * seam_scale) - 0.5);
		vec3 w = fwidth(world_pos * seam_scale) * 1.2;
		vec3 line = smoothstep(vec3(0.5) - w, vec3(0.5), g) * (vec3(1.0) - abs(world_normal));
		c *= mix(1.0, seam_dark, clamp(max(line.x, max(line.y, line.z)), 0.0, 1.0));
	}
	ALBEDO = mix(c, dust_colour, dust);
	ROUGHNESS = mix(roughness, 0.95, dust);
	METALLIC = metallic * (1.0 - dust);
}
