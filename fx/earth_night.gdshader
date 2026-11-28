shader_type spatial;
// Earth at night for the splash: dark continents with clustered city lights,
// dim ocean, a dawn terminator on the right and a blue atmosphere rim. Owner: A.
render_mode unshaded;

uniform vec3 sun_dir = vec3(0.92, 0.12, -0.38);

varying vec3 obj;
varying vec3 world_n;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p *= 2.07;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	obj = normalize(VERTEX);
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h = fbm(obj * 2.3 + vec3(5.2, 1.3, 2.8));
	float land = smoothstep(0.50, 0.52, h);
	float coast = smoothstep(0.50, 0.52, h) * (1.0 - smoothstep(0.55, 0.62, h));
	float day = smoothstep(-0.05, 0.35, dot(world_n, normalize(sun_dir)));

	// City lights: clumps of points, denser along coasts.
	float region = smoothstep(0.45, 0.72, fbm(obj * 9.0 + 11.0));
	float dots = step(0.80, noise(obj * 420.0)) * step(0.50, noise(obj * 130.0 + 3.0));
	float towns = step(0.84, noise(obj * 210.0 + 5.0)) * step(0.62, noise(obj * 60.0 + 7.0));
	float glow = smoothstep(0.66, 0.92, noise(obj * 55.0 + 7.0)) * 0.10;
	float city = land * region * (0.8 * dots + towns + glow) * (0.6 + 1.4 * coast);

	vec3 ocean = vec3(0.008, 0.016, 0.034);
	vec3 ground = vec3(0.020, 0.024, 0.030) + 0.012 * fbm(obj * 14.0);
	vec3 night = mix(ocean, ground, land) + vec3(1.0, 0.72, 0.38) * city * 1.6;
	vec3 lit = mix(vec3(0.06, 0.20, 0.42), vec3(0.20, 0.30, 0.18), land);
	float clouds = smoothstep(0.52, 0.72, fbm(obj * 4.5 + vec3(0.0, TIME * 0.004, 9.0)));
	night += vec3(0.020, 0.026, 0.040) * clouds;
	lit = mix(lit, vec3(0.85, 0.86, 0.9), clouds * 0.8);
	// A thin warm band where dawn crosses the terminator.
	float edge = smoothstep(-0.12, 0.05, dot(world_n, normalize(sun_dir))) * (1.0 - smoothstep(0.05, 0.3, dot(world_n, normalize(sun_dir))));
	vec3 col = mix(night, lit, day) + vec3(1.0, 0.45, 0.18) * edge * 0.22;
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.5);
	col += vec3(0.18, 0.42, 0.95) * fresnel * (0.35 + 0.9 * day);
	ALBEDO = col;
}
