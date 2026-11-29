shader_type spatial;
// Polar Rim ground (CB-003 §2.1): drawn over RunRoad's mesh, which keeps its
// shape. The Mars vertex colours only give the grain; the palette is the site's.
// detail (the graphics quality): 0 Low plain snow; 1 Medium the wind drifts;
// 2 High the tuned look; 3 Ultra wind ripples lit by the sun and glinting ice
// crystals.

uniform vec3 road : source_color;
uniform vec3 ground_dark : source_color;
uniform vec3 ground_light : source_color;
uniform float road_half = 4.9;
uniform int detail = 2;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float grain = clamp((dot(COLOR.rgb, vec3(0.299, 0.587, 0.114)) - 0.36) * 5.0, 0.0, 1.0);
	float drift = 0.5 + 0.5 * sin(world.x * 0.7 + sin(world.z * 0.11) * 3.0) * sin(world.z * 0.23);
	if (detail == 0) {
		drift = 0.5;
		grain = mix(grain, 0.5, 0.5);
	}
	vec3 snow = mix(ground_dark, ground_light, mix(grain, drift, 0.5));
	vec3 track = road * (0.82 + 0.3 * grain);
	float on_road = 1.0 - smoothstep(road_half - 0.6, road_half + 0.6, abs(world.x));
	ALBEDO = mix(snow, track, on_road);
	ROUGHNESS = 0.9;
	if (detail >= 3) {
		// Sastrugi: wind ripples across the snow, in the normal so the sun rakes them.
		float ph = world.x * 2.1 + world.z * 0.6 + sin(world.z * 0.31) * 2.5;
		vec3 n = normalize(vec3(cos(ph) * 0.22 * (1.0 - on_road), 1.0, cos(ph) * 0.07 * (1.0 - on_road)));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		// Ice crystals: tiny cells that flash as the view moves over them.
		vec2 cell = floor(world.xz * 9.0);
		float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		float flash = step(0.985, h) * pow(max(dot(normalize(VIEW + vec3(h - 0.5)), NORMAL), 0.0), 24.0);
		EMISSION = vec3(2.4, 2.6, 3.0) * flash * (1.0 - on_road);
		ROUGHNESS = mix(0.9, 0.55, 1.0 - on_road);
	}
}
