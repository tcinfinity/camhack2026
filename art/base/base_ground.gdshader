shader_type spatial;
// Layered dirt, drifts, gravel and terraced mesa strata. The vertex colour
// marks packed-dirt paths (r) and pads (g).

uniform vec3 dirt_dark : source_color = vec3(0.3, 0.16, 0.12);
uniform vec3 dirt : source_color = vec3(0.45, 0.26, 0.19);
uniform vec3 drift : source_color = vec3(0.58, 0.39, 0.29);
uniform vec3 packed : source_color = vec3(0.36, 0.22, 0.17);
uniform vec3 strata_dark : source_color = vec3(0.26, 0.14, 0.11);
uniform vec3 strata_light : source_color = vec3(0.5, 0.31, 0.23);

varying vec3 p;
varying vec3 n;

float hash(vec2 v) {
	return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 v) {
	vec2 i = floor(v);
	vec2 f = fract(v);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 v) {
	return noise(v) * 0.55 + noise(v * 2.3) * 0.3 + noise(v * 5.9) * 0.15;
}

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float mid = fbm(p.xz * 0.18);
	float fine = fbm(p.xz * 2.4);
	vec3 c = mix(dirt_dark, dirt, smoothstep(0.25, 0.7, mid));
	c *= mix(0.88, 1.1, fine);
	float flat_ground = smoothstep(0.86, 0.99, n.y);
	c = mix(c, drift, smoothstep(0.52, 0.75, fbm(p.xz * 0.055)) * flat_ground * 0.75);
	c = mix(c, dirt_dark * 0.75, smoothstep(0.78, 0.86, noise(p.xz * 6.0)) * 0.6);
	c = mix(c, packed, max(COLOR.r * 0.8, COLOR.g * 0.5));
	float band = fbm(vec2(p.y * 0.9, (p.x + p.z) * 0.02));
	float steep = max(smoothstep(2.5, 7.0, p.y), smoothstep(0.8, 0.55, n.y) * step(1.0, p.y));
	c = mix(c, mix(strata_dark, strata_light, smoothstep(0.3, 0.7, band)), steep);
	ALBEDO = c;
	ROUGHNESS = 0.97;
	SPECULAR = 0.15;
	NORMAL_MAP = vec3(noise(p.xz * 1.7), noise(p.zx * 1.7 + 31.0), 1.0);
	NORMAL_MAP_DEPTH = 0.1;
}
