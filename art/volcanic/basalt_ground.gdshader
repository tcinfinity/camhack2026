shader_type spatial;
// Volcanic ground (CB-005): drawn over RunRoad's mesh, which keeps its shape.
// Black basalt with an ash-grey track. Glowing cracks flow on the open ground
// only: a glow on a lane must always mean a hazard. The banks of the lava
// rivers (VolcanicScenery.river_x) glow with their light, and so does the rock
// round an open crack.

uniform vec3 road : source_color;
uniform vec3 ground_dark : source_color;
uniform vec3 ground_light : source_color;
uniform vec3 hot : source_color;
uniform vec3 warm : source_color;
uniform float crack_amount = 0.5;
uniform float road_half = 4.9;
uniform float crack_from = 7.5;     // no glow closer to the road centre than this
uniform float energy = 2.9;         // LavaFX, per graphics quality
uniform float core = 1.0;
uniform int detail = 2;
uniform float river_base = 13.0;    // VolcanicScenery.river_x, for the glow on the banks
uniform float river_width = 3.4;
uniform float river_reach = 1.5;    // metres the banks' glow falls off over
uniform float river_glow = 0.0;     // 0: no rivers beside this ground
uniform bool natural = false;       // thin, dim, uneven cracks (the last fight)

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hash22(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.xx + a.yz) * a.zy);
}

// Distance to the nearest Voronoi cell edge: small along the cracks.
float cell_edge(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float first = 8.0;
	float second = 8.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 g = vec2(float(x), float(y));
			vec2 d = g + hash22(i + g) - f;
			float l = dot(d, d);
			if (l < first) {
				second = first;
				first = l;
			} else if (l < second) {
				second = l;
			}
		}
	}
	return sqrt(second) - sqrt(first);
}

void fragment() {
	float grain = clamp((dot(COLOR.rgb, vec3(0.299, 0.587, 0.114)) - 0.36) * 5.0, 0.0, 1.0);
	float drift = 0.5 + 0.5 * sin(world.x * 0.53 + sin(world.z * 0.13) * 3.0) * sin(world.z * 0.29);
	vec3 rock = mix(ground_dark, ground_light, grain * drift);
	vec3 track = road * (0.75 + 0.45 * grain);
	float on_road = 1.0 - smoothstep(road_half - 0.6, road_half + 0.6, abs(world.x));
	ALBEDO = mix(rock, track, on_road);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;

	vec2 p = world.xz * 0.22;
	p += vec2(sin(world.z * 0.31), sin(world.x * 0.27)) * 0.18;   // crooked edges
	float edge = cell_edge(p);
	float line = 1.0 - smoothstep(0.015, 0.075, edge);
	float halo = 1.0 - smoothstep(0.02, 0.26, edge);
	// patches: only some stretches are cracked open
	float patch_noise = 0.5 + 0.5 * sin(world.x * 0.09 + 1.7) * sin(world.z * 0.047 + sin(world.x * 0.05));
	float open = smoothstep(1.0 - crack_amount, 1.15 - crack_amount, patch_noise);
	// the open floor only: not on the track, nor up the canyon walls
	float off = smoothstep(crack_from, crack_from + 2.0, abs(world.x))
		* (1.0 - smoothstep(36.0, 50.0, abs(world.x)));
	float flow = 0.5 + 0.5 * sin(world.z * 1.3 + world.x * 0.7 + TIME * 1.6);
	float crack = line * open * off;
	float gain = energy / 2.9;
	vec3 fire = mix(warm, hot, flow * flow) * (1.7 + 1.4 * flow) * gain;
	// the hottest middle of a crack runs white (not on Mk I: it would clip flat)
	float centre = 1.0 - smoothstep(0.0, 0.03, edge);
	fire = mix(fire, mix(hot, vec3(1.0, 0.96, 0.85), 0.5) * energy * 1.3, centre * min(core, 1.0) * flow);
	vec3 glow = fire * crack;
	// the rock round an open crack is red hot
	glow += vec3(warm.r, warm.g * 0.4, warm.b * 0.2) * halo * open * off * 0.35 * gain;
	if (detail >= 3) {
		// fine hairline cracks between the big ones
		float fine = 1.0 - smoothstep(0.01, 0.05, cell_edge(p * 3.3 + 2.7));
		glow += warm * fine * open * off * (1.0 - line) * 0.8 * gain * (0.6 + 0.4 * flow);
	}
	// the banks of the lava rivers are lit by them, never the road
	float d = -world.z;
	float river = 0.0;
	for (int s = 0; s < 2; s++) {
		float side = s == 0 ? -1.0 : 1.0;
		float phase = s == 0 ? 0.0 : 2.4;
		float rx = side * (river_base + 1.5 * sin(d * 0.043 + phase) + 0.8 * sin(d * 0.11 + phase * 2.0));
		float out_m = max(abs(world.x - rx) - river_width * 0.5, 0.0);
		river += exp(-out_m / river_reach);
	}
	river *= smoothstep(road_half + 0.8, crack_from, abs(world.x)) * river_glow;
	glow += vec3(warm.r, warm.g * 0.55, warm.b * 0.3) * river * 0.4 * gain;
	if (natural) {
		float broken = smoothstep(0.35, 0.7, 0.5 + 0.5 * sin(p.x * 2.3 + sin(p.y * 1.9) * 2.0) * sin(p.y * 1.7 + p.x));
		crack = (1.0 - smoothstep(0.004, 0.03, edge)) * broken * open * off;
		float slow = 0.5 + 0.5 * sin(world.z * 0.4 + world.x * 0.3 + TIME * 0.35);
		glow = mix(vec3(0.3, 0.03, 0.004), vec3(0.75, 0.17, 0.025), slow) * crack;
		glow += vec3(0.09, 0.012, 0.0) * river;
	}
	EMISSION = glow;
	ALBEDO = mix(ALBEDO, natural ? vec3(0.06, 0.01, 0.0) : warm * 0.4, crack);
	ALBEDO = mix(ALBEDO, ALBEDO * 0.6 + warm * 0.08, clamp(river, 0.0, 1.0));
}
