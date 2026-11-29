shader_type spatial;
// The ground seen from the lander's nose (CB-002 §1.4). Three scales of noise
// and two sizes of craters in world space, so there is always detail to read
// height and drift from, at 100 m and at 1 m.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 light_soil : source_color = vec3(0.72, 0.40, 0.24);
uniform vec3 dark_soil : source_color = vec3(0.42, 0.21, 0.14);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hash(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// A bowl with a bright rim in some cells: returns shade to add (-1..1).
float crater(vec2 at, float cell, float chance) {
	vec2 id = floor(at / cell);
	vec2 rnd = hash(id);
	if (rnd.x > chance) {
		return 0.0;
	}
	vec2 centre = (id + 0.25 + 0.5 * hash(id + 7.3)) * cell;
	float r = cell * (0.08 + 0.16 * rnd.y);
	float d = length(at - centre) / r;
	float bowl = (1.0 - smoothstep(0.55, 0.95, d)) * -0.45;
	float rim = smoothstep(0.75, 1.0, d) * (1.0 - smoothstep(1.0, 1.45, d)) * 0.5;
	// The sun side of the bowl is lit.
	float side = dot(normalize(at - centre + 0.001), vec2(0.7, 0.7));
	return bowl * (1.0 + side * 0.8) + rim * (1.0 - side * 0.4);
}

void fragment() {
	vec2 p = world_pos.xz;
	float big = texture(noise, p / 190.0).r;
	float mid = texture(noise, p / 31.0 + 0.37).r;
	float fine = texture(noise, p / 4.3 + 0.11).r;
	float grit = texture(noise, p / 0.9).r;
	float tone = big * 0.5 + mid * 0.3 + fine * 0.2;
	vec3 col = mix(dark_soil, light_soil, smoothstep(0.36, 0.66, tone));
	col *= 0.84 + 0.32 * grit;
	col *= 1.0 + crater(p, 38.0, 0.45) + crater(p + 11.0, 9.0, 0.35) * 0.8 + crater(p + 3.0, 2.4, 0.25) * 0.6;
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
