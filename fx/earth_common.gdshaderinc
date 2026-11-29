// The splash Earth's shared fields: noise and the cloud cover. Included by
// earth_night.gdshader (the ground) and earth_clouds.gdshader (the cloud
// shell), so the ground's cloud shadows line up with the clouds. All in object
// space, on the unit sphere, with +Y the pole. Owner: A.

float e_sq(float x) { return x * x; }  // pow(x, 2.0) is undefined for x < 0

// A hash with no sin(): stable at the high frequencies the city lights use.
vec3 e_hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Gradient noise, about -0.8..0.8.
float e_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float n000 = dot(e_hash3(i) * 2.0 - 1.0, f);
	float n100 = dot(e_hash3(i + vec3(1.0, 0.0, 0.0)) * 2.0 - 1.0, f - vec3(1.0, 0.0, 0.0));
	float n010 = dot(e_hash3(i + vec3(0.0, 1.0, 0.0)) * 2.0 - 1.0, f - vec3(0.0, 1.0, 0.0));
	float n110 = dot(e_hash3(i + vec3(1.0, 1.0, 0.0)) * 2.0 - 1.0, f - vec3(1.0, 1.0, 0.0));
	float n001 = dot(e_hash3(i + vec3(0.0, 0.0, 1.0)) * 2.0 - 1.0, f - vec3(0.0, 0.0, 1.0));
	float n101 = dot(e_hash3(i + vec3(1.0, 0.0, 1.0)) * 2.0 - 1.0, f - vec3(1.0, 0.0, 1.0));
	float n011 = dot(e_hash3(i + vec3(0.0, 1.0, 1.0)) * 2.0 - 1.0, f - vec3(0.0, 1.0, 1.0));
	float n111 = dot(e_hash3(i + vec3(1.0)) * 2.0 - 1.0, f - vec3(1.0));
	return mix(mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
			mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y), u.z);
}

float e_fbm(vec3 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < octaves; i++) {
		v += a * e_noise(p);
		p = p * 2.02 + vec3(19.1, 7.3, 3.7);
		a *= 0.5;
	}
	return v;
}

// Cloud cover 0..1: swirled fbm, thick along the equator and the storm tracks,
// thin over the subtropics. It turns slowly around the pole with time.
float earth_clouds(vec3 p, float t, int detail) {
	float a = t * 0.004;
	float ca = cos(a);
	float sa = sin(a);
	p = vec3(ca * p.x + sa * p.z, p.y, -sa * p.x + ca * p.z);
	vec3 w = vec3(e_fbm(p * 2.0 + vec3(1.0, 5.0, 3.0), 3), e_fbm(p * 2.0 + vec3(7.0, 2.0, 9.0), 3),
			e_fbm(p * 2.0 + vec3(4.0, 8.0, 6.0), 3));
	float c = e_fbm(p * 3.0 + 2.4 * w, detail - 1);
	float lat = abs(p.y);
	float band = 0.10 * exp(-e_sq(lat / 0.10)) + 0.12 * exp(-e_sq((lat - 0.80) / 0.14))
			- 0.10 * exp(-e_sq((lat - 0.42) / 0.12));
	return smoothstep(-0.06, 0.16, c + band);
}

// Sunlight after its path through the air: reddened near the terminator.
vec3 earth_sun_color(float mu) {
	return mix(vec3(1.0, 0.38, 0.12), vec3(1.0, 0.96, 0.90), smoothstep(0.0, 0.25, mu));
}
