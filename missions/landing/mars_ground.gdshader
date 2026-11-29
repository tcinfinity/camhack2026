shader_type spatial;
// The ground seen from the lander's nose (CB-002 §1.4). Three scales of noise
// and two sizes of craters in world space, so there is always detail to read
// height and drift from, at 100 m and at 1 m.
// detail (the graphics quality): 0 Low = the broad tones and big craters only;
// 1 Medium adds the grit and middle craters; 2 High everything (the tuned
// look); 3 Ultra adds sand streaming over the ground with the wind and relief
// that catches the sun.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 light_soil : source_color = vec3(0.72, 0.40, 0.24);
uniform vec3 dark_soil : source_color = vec3(0.42, 0.21, 0.14);
uniform int detail = 2;
uniform vec2 wind = vec2(7.0, 2.5);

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
	float fine = detail >= 1 ? texture(noise, p / 4.3 + 0.11).r : 0.5;
	float tone = big * 0.5 + mid * 0.3 + fine * 0.2;
	vec3 col = mix(dark_soil, light_soil, smoothstep(0.36, 0.66, tone));
	float shade = crater(p, 38.0, 0.45);
	if (detail >= 1) {
		col *= 0.84 + 0.32 * texture(noise, p / 0.9).r;
		shade += crater(p + 11.0, 9.0, 0.35) * 0.8;
	}
	if (detail >= 2) {
		shade += crater(p + 3.0, 2.4, 0.25) * 0.6;
	}
	col *= 1.0 + shade;
	if (detail >= 3) {
		// Sand streaming downwind: long thin streaks that drift along.
		vec2 along = normalize(wind);
		vec2 q = vec2(dot(p, along), dot(p, vec2(-along.y, along.x)));
		float streak = texture(noise, vec2(q.x / 26.0 - TIME * length(wind) / 26.0, q.y / 1.6)).r;
		float gust = texture(noise, p / 60.0 - along * TIME * 0.05).r;
		col = mix(col, light_soil * 1.12, smoothstep(0.55, 0.8, streak) * smoothstep(0.35, 0.7, gust) * 0.45);
		// Relief: ripples across the wind and lumps, lit by the sun.
		float e = 0.35;
		float h0 = texture(noise, p / 3.1).r + 0.5 * sin(q.x * 2.4 + texture(noise, p / 9.0).r * 6.0);
		float hx = texture(noise, (p + vec2(e, 0.0)) / 3.1).r
			+ 0.5 * sin(dot(p + vec2(e, 0.0), along) * 2.4 + texture(noise, (p + vec2(e, 0.0)) / 9.0).r * 6.0);
		float hz = texture(noise, (p + vec2(0.0, e)) / 3.1).r
			+ 0.5 * sin(dot(p + vec2(0.0, e), along) * 2.4 + texture(noise, (p + vec2(0.0, e)) / 9.0).r * 6.0);
		vec3 n = normalize(vec3(-(hx - h0) * 0.6, 1.0, -(hz - h0) * 0.6));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
