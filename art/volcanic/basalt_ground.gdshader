shader_type spatial;
// Volcanic ground (CB-005): drawn over RunRoad's mesh, which keeps its shape.
// Black basalt with an ash-grey track. Glowing cracks flow on the open ground
// only: a glow on a lane must always mean a hazard.

uniform vec3 road : source_color;
uniform vec3 ground_dark : source_color;
uniform vec3 ground_light : source_color;
uniform vec3 hot : source_color;
uniform vec3 warm : source_color;
uniform float crack_amount = 0.5;
uniform float road_half = 4.9;
uniform float crack_from = 7.5;     // no glow closer to the road centre than this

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
	// patches: only some stretches are cracked open
	float patch_noise = 0.5 + 0.5 * sin(world.x * 0.09 + 1.7) * sin(world.z * 0.047 + sin(world.x * 0.05));
	float open = smoothstep(1.0 - crack_amount, 1.15 - crack_amount, patch_noise);
	// the open floor only: not on the track, nor up the canyon walls
	float off = smoothstep(crack_from, crack_from + 2.0, abs(world.x))
		* (1.0 - smoothstep(36.0, 50.0, abs(world.x)));
	float flow = 0.5 + 0.5 * sin(world.z * 1.3 + world.x * 0.7 + TIME * 1.6);
	float crack = line * open * off;
	EMISSION = mix(warm, hot, flow * flow) * crack * (1.6 + 1.2 * flow);
	ALBEDO = mix(ALBEDO, warm * 0.4, crack);
}
