// Lava surface shared by rivers and hazard flows: plates of crust carried on a
// melt, flow-mapped (two phases of the same field, cross-faded, so it shears and
// keeps moving without stretching), coloured by temperature.

uniform vec3 hot : source_color;
uniform vec3 warm : source_color;
uniform vec3 crust : source_color;
uniform float crust_amount = 0.5;
uniform float energy = 1.9;

vec2 lava_hash2(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.xx + a.yz) * a.zy);
}

float lava_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(lava_hash2(i).x, lava_hash2(i + vec2(1, 0)).x, f.x),
		mix(lava_hash2(i + vec2(0, 1)).x, lava_hash2(i + vec2(1, 1)).x, f.x), f.y);
}

// x: distance to the nearest plate edge, y: that plate's random value
vec2 lava_plates(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float first = 8.0;
	float second = 8.0;
	float id = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 g = vec2(float(x), float(y));
			vec2 h = lava_hash2(i + g);
			vec2 d = g + h - f;
			float l = dot(d, d);
			if (l < first) {
				second = first;
				first = l;
				id = h.y;
			} else if (l < second) {
				second = l;
			}
		}
	}
	return vec2(sqrt(second) - sqrt(first), id);
}

// Temperature 0..1 of the surface at `p` metres, x along the flow. `cold`
// closes the crust over. Plates are drawn out along the flow, with ropy folds.
float lava_field(vec2 p, float cold) {
	vec2 warp = vec2(lava_noise(p * 1.3), lava_noise(p * 1.3 + 7.3)) - 0.5;
	vec2 cell = lava_plates(p * vec2(0.6, 1.05) + warp * 1.7);
	float fold = sin(p.x * 11.0 + abs(lava_noise(p * vec2(0.4, 1.4)) - 0.5) * 22.0);
	float rough = lava_noise(p * 6.0 + warp * 2.0);
	// broad windows where the crust has broken up and the melt shows
	float open = smoothstep(0.38, 0.72, lava_noise(p * vec2(0.4, 0.8) + 3.1) * 0.75 + lava_noise(p * 2.1) * 0.25 - cold * 0.45 - crust_amount * 0.1);
	float seam = (1.0 - smoothstep(0.01, 0.04 + 0.14 * (1.0 - cold) + rough * 0.08, cell.x))
		* smoothstep(0.2, 0.55, lava_noise(p * 1.9 + 11.0));   // broken, not a net
	float plate = 0.08 + 0.14 * rough * cell.y + 0.2 * (1.0 - smoothstep(0.0, 0.45, cell.x)) + 0.07 * fold * (1.0 - cold * 0.5);
	float melt = 0.55 + 0.45 * lava_noise(p * vec2(1.3, 3.0) - warp * 2.0) + 0.06 * fold;
	float t = mix(plate, 0.55 + 0.4 * rough, seam * (1.0 - cold * 0.6));
	return mix(t, melt, open);
}

// The field carried along at `vel` metres per second.
float lava_flowing(vec2 p, vec2 vel, float time, float cold) {
	const float PERIOD = 3.0;
	float a = fract(time / PERIOD);
	float b = fract(time / PERIOD + 0.5);
	float first = lava_field(p - vel * a * PERIOD, cold);
	float second = lava_field(p - vel * b * PERIOD + vec2(5.7, 3.9), cold);
	return mix(first, second, abs(1.0 - 2.0 * a));
}

// Emitted colour at temperature `t`: rock, dull red, orange, yellow.
vec3 lava_colour(float t) {
	vec3 c = mix(crust * 0.35, crust * 1.4, smoothstep(0.05, 0.3, t));
	c = mix(c, warm * 0.55, smoothstep(0.28, 0.48, t));
	c = mix(c, warm * energy, smoothstep(0.46, 0.66, t));
	return mix(c, hot * energy * 1.15, smoothstep(0.68, 0.95, t));
}
