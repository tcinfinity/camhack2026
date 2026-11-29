// Lava surface shared by rivers and hazard flows: plates of crust carried on a
// melt, flow-mapped (two phases of the same field, cross-faded, so it shears and
// keeps moving without stretching), coloured by temperature: black crust, dull
// red seams, orange melt, yellow and white-hot cores. HDR, so the glow blooms it.
// energy / core / detail are set per graphics quality by LavaFX.

uniform vec3 hot : source_color;
uniform vec3 warm : source_color;
uniform vec3 crust : source_color;
uniform float crust_amount = 0.5;
uniform float energy = 2.9;         // HDR gain of the melt
uniform float core = 1.0;           // white-hot cores: 0 none (Low, Mk I) .. 1.35 (Ultra)
uniform int detail = 2;             // 0 Low (cheap noise lava) .. 3 Ultra (glints)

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
	float open = smoothstep(0.34, 0.66, lava_noise(p * vec2(0.4, 0.8) + 3.1) * 0.75 + lava_noise(p * 2.1) * 0.25 - cold * 0.45 - crust_amount * 0.1);
	// the seams between plates: wide and bright while hot, broken, not a net
	float seam = (1.0 - smoothstep(0.015, 0.06 + 0.16 * (1.0 - cold) + rough * 0.08, cell.x))
		* smoothstep(0.15, 0.5, lava_noise(p * 1.9 + 11.0));
	float plate = 0.08 + 0.14 * rough * cell.y + 0.22 * (1.0 - smoothstep(0.0, 0.45, cell.x)) + 0.07 * fold * (1.0 - cold * 0.5);
	float melt = 0.6 + 0.42 * lava_noise(p * vec2(1.3, 3.0) - warp * 2.0) + 0.06 * fold;
	float t = mix(plate, 0.62 + 0.4 * rough, seam * (1.0 - cold * 0.6));
	return mix(t, melt, open);
}

// Low: the same kind of surface from value noise alone (no plates): melt
// windows and glowing veins in a dark crust, a fraction of the cost.
float lava_field_cheap(vec2 p, float cold) {
	float n = lava_noise(p * vec2(0.45, 0.85)) * 0.6 + lava_noise(p * vec2(1.3, 2.4) + 4.1) * 0.3
		+ lava_noise(p * 4.1) * 0.1;
	float open = smoothstep(0.42, 0.66, n - cold * 0.4 - crust_amount * 0.08);
	float vein = 1.0 - smoothstep(0.0, 0.07, abs(lava_noise(p * vec2(0.8, 1.5) + 9.0) - 0.5));
	float t = mix(0.1 + 0.18 * n, 0.66, vein * (1.0 - cold * 0.7));
	return mix(t, 0.62 + 0.4 * n, open);
}

// The field carried along at `vel` metres per second.
float lava_flowing(vec2 p, vec2 vel, float time, float cold) {
	const float PERIOD = 3.0;
	float a = fract(time / PERIOD);
	float b = fract(time / PERIOD + 0.5);
	vec2 pa = p - vel * a * PERIOD;
	vec2 pb = p - vel * b * PERIOD + vec2(5.7, 3.9);
	float w = abs(1.0 - 2.0 * a);
	if (detail == 0) {
		return mix(lava_field_cheap(pa, cold), lava_field_cheap(pb, cold), w);
	}
	// the cross-fade flattens the contrast half-way: stretch it back out
	float t = mix(lava_field(pa, cold), lava_field(pb, cold), w);
	float mid = 1.0 - abs(1.0 - 2.0 * w);
	return clamp(0.5 + (t - 0.5) * (1.0 + 0.35 * mid), 0.0, 1.0);
}

// Ultra: brighter glints running over the hottest melt.
float lava_glints(vec2 p, float time) {
	float g = lava_noise(p * 6.5 + vec2(time * 1.7, -time * 0.9))
		* lava_noise(p * 4.7 - vec2(time * 1.1, time * 0.45));
	return smoothstep(0.36, 0.6, g);
}

// Emitted colour at temperature `t`: black rock, dull red, orange, yellow and,
// where it is hottest, white.
vec3 lava_colour(float t) {
	vec3 c = mix(crust * 0.3, crust * 1.6, smoothstep(0.05, 0.3, t));
	vec3 red = vec3(warm.r, warm.g * 0.32, warm.b * 0.2);
	c = mix(c, red * (0.35 + 0.3 * energy), smoothstep(0.26, 0.46, t));
	c = mix(c, warm * energy, smoothstep(0.44, 0.62, t));
	c = mix(c, hot * energy * 1.2, smoothstep(0.62, 0.84, t));
	vec3 white = mix(hot, vec3(1.0, 0.97, 0.88), 0.6) * energy * (1.25 + 0.6 * core);
	return mix(c, white, smoothstep(0.82, 1.0, t) * min(core, 1.0));
}
