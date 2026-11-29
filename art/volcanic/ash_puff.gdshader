shader_type spatial;
// One billow of an ash column: a lumpy ball, not a flat disc. Its shape is
// eaten by noise, shaded as a sphere and lit from below by the crater, and the
// underside glows while it is young. COLOR is the particle's smoke colour.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 glow : source_color = vec3(1.0, 0.36, 0.08);

varying flat float seed;
varying flat float age;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float billows(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.3 + 4.0) * 0.3 + noise(p * 5.1 + 9.0) * 0.15;
}

void vertex() {
	seed = float(INSTANCE_ID) * 7.31;
	age = INSTANCE_CUSTOM.y;
	// face the camera, keeping the particle's spin and size
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
		normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	face[3] = vec4((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz, 1.0);
	float size = length(MODEL_MATRIX[0].xyz);
	float spin = seed + TIME * 0.12;
	VERTEX.xy = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * VERTEX.xy;
	MODELVIEW_MATRIX = VIEW_MATRIX * face
		* mat4(vec4(size, 0, 0, 0), vec4(0, size, 0, 0), vec4(0, 0, size, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float churn = billows(p * 2.1 + seed + vec2(0.0, TIME * 0.22));
	float r = length(p) + (churn - 0.5) * 0.9;
	float body = 1.0 - smoothstep(0.55, 0.98, r);
	// sphere shading, broken up by the lumps
	vec3 n = normalize(vec3(p.x, -p.y, sqrt(max(1.0 - dot(p, p), 0.0)) + 0.15));
	float lump = billows(p * 3.4 + seed + vec2(0.0, TIME * 0.22));
	n = normalize(n + vec3(lump - 0.5, churn - 0.5, 0.0) * 1.6);
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float under = clamp(dot(n, -up) * 0.7 + 0.35, 0.0, 1.0);
	float sky = clamp(dot(n, normalize(up + vec3(-0.6, 0.0, 0.3))), 0.0, 1.0);
	vec3 smoke = COLOR.rgb * (0.45 + 1.1 * sky + 0.5 * lump);
	float fire = 1.0 - smoothstep(0.02, 0.3, age);
	ALBEDO = smoke + glow * under * under * (fire * 1.8 + 0.07);
	ALPHA = COLOR.a * body * clamp(0.55 + churn, 0.0, 1.0);
}
