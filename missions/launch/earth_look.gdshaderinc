// Shared by the launch Earth's shaders (earth_planet, earth_clouds and
// earth_atmosphere): 3D gradient and value noise, fbm that stops adding
// octaves once they are smaller than a pixel, the cloud cover (drawn by the
// cloud shell and shadowed on the ground from the same function, so the two
// agree) and the colour of the air. All in object space on the unit globe:
// north is +Y. Owner: E.

// Turns each octave off the grid so the layers do not line up.
const mat3 EARTH_OCT = mat3(vec3(0.00, 0.80, 0.60), vec3(-0.80, 0.36, -0.48), vec3(-0.60, -0.48, 0.64));

// A bell curve: 1 at 0, falling off either side (safe for negative x, unlike pow).
float earth_bell(float x) {
	return exp(-x * x);
}

vec3 earth_hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Gradient noise, about -0.7 .. 0.7.
float earth_gnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(earth_hash33(i) * 2.0 - 1.0, f);
	float b = dot(earth_hash33(i + vec3(1.0, 0.0, 0.0)) * 2.0 - 1.0, f - vec3(1.0, 0.0, 0.0));
	float c = dot(earth_hash33(i + vec3(0.0, 1.0, 0.0)) * 2.0 - 1.0, f - vec3(0.0, 1.0, 0.0));
	float d = dot(earth_hash33(i + vec3(1.0, 1.0, 0.0)) * 2.0 - 1.0, f - vec3(1.0, 1.0, 0.0));
	float e = dot(earth_hash33(i + vec3(0.0, 0.0, 1.0)) * 2.0 - 1.0, f - vec3(0.0, 0.0, 1.0));
	float g = dot(earth_hash33(i + vec3(1.0, 0.0, 1.0)) * 2.0 - 1.0, f - vec3(1.0, 0.0, 1.0));
	float h = dot(earth_hash33(i + vec3(0.0, 1.0, 1.0)) * 2.0 - 1.0, f - vec3(0.0, 1.0, 1.0));
	float k = dot(earth_hash33(i + vec3(1.0, 1.0, 1.0)) * 2.0 - 1.0, f - vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(a, b, u.x), mix(c, d, u.x), u.y), mix(mix(e, g, u.x), mix(h, k, u.x), u.y), u.z);
}

// Three values of smooth value noise at once (for warping), each 0 .. 1.
vec3 earth_vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(earth_hash33(i), earth_hash33(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(earth_hash33(i + vec3(0.0, 1.0, 0.0)), earth_hash33(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(earth_hash33(i + vec3(0.0, 0.0, 1.0)), earth_hash33(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(earth_hash33(i + vec3(0.0, 1.0, 1.0)), earth_hash33(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

// Fractal gradient noise around 0. `footprint` is one pixel in the units of
// `p`: octaves finer than a pixel fade out and stop, which keeps the far side
// and the limb from shimmering and costs less there.
float earth_fbm(vec3 p, int octs, float footprint) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < octs; i++) {
		float fade = 1.0 - smoothstep(0.25, 0.5, footprint);
		if (fade <= 0.0) {
			break;
		}
		sum += amp * earth_gnoise(p) * fade;
		p = EARTH_OCT * p * 2.03 + vec3(0.13, 0.71, 0.37);
		footprint *= 2.03;
		amp *= 0.5;
	}
	return sum;
}

// Ridged noise, 0 .. about 1: sharp crests like mountain chains.
float earth_ridged(vec3 p, int octs, float footprint) {
	float sum = 0.0;
	float amp = 0.5;
	float weight = 1.0;
	for (int i = 0; i < octs; i++) {
		float fade = 1.0 - smoothstep(0.25, 0.5, footprint);
		if (fade <= 0.0) {
			break;
		}
		float r = clamp(1.0 - abs(earth_gnoise(p)) * 1.8, 0.0, 1.0);
		r *= r;
		sum += amp * r * weight * fade;
		weight = clamp(r * 1.6, 0.0, 1.0);   // detail gathers on the crests
		p = EARTH_OCT * p * 2.07 + vec3(0.41, 0.19, 0.83);
		footprint *= 2.07;
		amp *= 0.5;
	}
	return sum;
}

// A smooth random vector field, about -0.9 .. 0.9 per axis, for domain warps.
vec3 earth_warp(vec3 p, int octs) {
	vec3 sum = vec3(0.0);
	float amp = 0.5;
	for (int i = 0; i < octs; i++) {
		sum += amp * (earth_vnoise3(p) * 2.0 - 1.0);
		p = EARTH_OCT * p * 2.03;
		amp *= 0.5;
	}
	return sum;
}

// `g` turned about `axis` by an angle that grows towards the centre: the
// cloud around a low pressure system winds into a spiral. `size` is in
// 1 - cos(angle from the centre); the sign of `turns` sets the spin.
vec3 earth_swirl(vec3 g, vec3 axis, float size, float turns) {
	float a = turns * exp(-(1.0 - dot(g, axis)) / size);
	float c = cos(a);
	float s = sin(a);
	return g * c + cross(axis, g) * s + axis * dot(axis, g) * (1.0 - c);
}

// How close `g` is to a storm centre, 0 .. 1.
float earth_eye(vec3 g, vec3 axis, float size) {
	return exp(-(1.0 - dot(g, axis)) / size);
}

// Cloud cover 0 .. 1 over the unit direction `g` at time `t` (seconds): bands
// thick on the equator and the storm tracks, thin over the subtropical
// deserts, drawn out along the latitudes, wound into a few cyclones, and
// slowly drifting and changing.
float earth_cloud(vec3 g, float t, int octs, float footprint) {
	// The whole deck drifts east a little faster than the ground turns.
	float spin = t * 0.0008;
	float cs = cos(spin);
	float sn = sin(spin);
	vec3 q = vec3(g.x * cs + g.z * sn, g.y, g.z * cs - g.x * sn);
	// Lows in the North Atlantic, North Pacific and Southern Ocean, a hurricane
	// off the Caribbean and a cyclone in the Indian Ocean (north turns one way,
	// south the other).
	q = earth_swirl(q, vec3(-0.3214, 0.7660, 0.5567), 0.022, 4.5);
	q = earth_swirl(q, vec3(0.1732, 0.7431, -0.6463), 0.026, 4.0);
	q = earth_swirl(q, vec3(0.5332, -0.7880, 0.3078), 0.024, -4.5);
	q = earth_swirl(q, vec3(-0.5792, -0.7071, -0.4056), 0.020, -4.0);
	q = earth_swirl(q, vec3(-0.7875, 0.2756, 0.5514), 0.006, 6.0);
	q = earth_swirl(q, vec3(0.9330, -0.2588, 0.2500), 0.007, -5.5);
	float eyes = earth_eye(q, vec3(-0.3214, 0.7660, 0.5567), 0.010)
			+ earth_eye(q, vec3(0.1732, 0.7431, -0.6463), 0.012)
			+ earth_eye(q, vec3(0.5332, -0.7880, 0.3078), 0.011)
			+ earth_eye(q, vec3(-0.5792, -0.7071, -0.4056), 0.010)
			+ earth_eye(q, vec3(-0.7875, 0.2756, 0.5514), 0.003)
			+ earth_eye(q, vec3(0.9330, -0.2588, 0.2500), 0.003);
	// Two levels of warp, slowly evolving, give the curls and filaments.
	vec3 w = earth_warp(q * 2.2 + vec3(0.0, t * 0.0025, 0.0), 3);
	vec3 w2 = earth_warp(q * 5.0 + w * 1.4 - vec3(t * 0.002, 0.0, 0.0), 2);
	vec3 r = q + w * 0.20 + w2 * 0.06;
	// Squashed north-south: the westerlies draw the cloud out into streaks.
	float base = earth_fbm(r * vec3(3.2, 6.0, 3.2), octs, footprint * 6.0);
	float lat = abs(degrees(asin(clamp(g.y, -1.0, 1.0))));
	float belt = 0.10 * earth_bell(lat / 8.0) + 0.13 * earth_bell((lat - 56.0) / 13.0)
			- 0.09 * earth_bell((lat - 24.0) / 9.0) + 0.05 * smoothstep(70.0, 85.0, lat);
	float c = base + belt + min(eyes, 1.0) * 0.18 - 0.02;
	return smoothstep(-0.10, 0.16, c);   // about 40 % cover, as seen from orbit
}

// The cloud as drawn: up close the soft cover breaks into cells and wisps with
// crisp edges, as from orbit; the fine octaves fade out below a pixel, so far
// off it is the cover with sharper edges. Clear sky stays clear.
float earth_cloud_crisp(vec3 g, float t, int octs, float footprint) {
	float soft = earth_cloud(g, t, octs, footprint);
	if (soft <= 0.0) {
		return 0.0;
	}
	float fine = earth_fbm(g * 900.0 + vec3(0.0, t * 0.01, 0.0), 4, footprint * 900.0);
	return smoothstep(0.35, 0.75, soft + fine * 0.9);
}

// Light from a sun `mu` above the horizon (cosine): white by day, orange and
// red through the long air path at dawn and dusk.
vec3 earth_sunlight(float mu) {
	return mix(vec3(1.30, 0.46, 0.18), vec3(1.15, 1.10, 1.02), smoothstep(0.0, 0.42, mu));
}

// The colour the air scatters towards the eye where the sun is `mu` above the
// local horizon (cosine), at height share `h` (0 the ground .. 1 the top):
// pale blue near the ground, deep blue higher up, red and orange low over the
// terminator, and nearly nothing on the night side.
vec3 earth_air(float mu, float h) {
	vec3 blue = mix(vec3(0.42, 0.66, 1.00), vec3(0.13, 0.32, 1.00), smoothstep(0.0, 0.55, h));
	// High air stays sunlit a little after the ground below is dark.
	float lit = smoothstep(-0.20, 0.10, mu);
	vec3 col = blue * lit * (0.25 + 0.75 * smoothstep(-0.05, 0.32, mu));
	float dusk = earth_bell((mu + 0.02) / 0.13) * (1.0 - smoothstep(0.1, 0.65, h));
	vec3 warm = mix(vec3(1.00, 0.22, 0.05), vec3(1.00, 0.58, 0.26), smoothstep(0.0, 0.45, h));
	return mix(col, warm * lit, dusk * 0.85);
}
