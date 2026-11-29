shader_type spatial;
// Polar Rim ground (CB-003 §2.1): drawn over RunRoad's mesh, which keeps its
// shape. The Mars vertex colours only give the grain; the palette is the site's.

uniform vec3 road : source_color;
uniform vec3 ground_dark : source_color;
uniform vec3 ground_light : source_color;
uniform float road_half = 4.9;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float grain = clamp((dot(COLOR.rgb, vec3(0.299, 0.587, 0.114)) - 0.36) * 5.0, 0.0, 1.0);
	float drift = 0.5 + 0.5 * sin(world.x * 0.7 + sin(world.z * 0.11) * 3.0) * sin(world.z * 0.23);
	vec3 snow = mix(ground_dark, ground_light, mix(grain, drift, 0.5));
	vec3 track = road * (0.82 + 0.3 * grain);
	float on_road = 1.0 - smoothstep(road_half - 0.6, road_half + 0.6, abs(world.x));
	ALBEDO = mix(snow, track, on_road);
	ROUGHNESS = 0.9;
}
