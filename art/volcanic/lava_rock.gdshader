shader_type spatial;
// A lava bomb or boulder: dark knobbly rock split by glowing cracks that
// breathe. The cracks are fixed to the rock, so it is seen to tumble.
render_mode unshaded;

uniform vec3 hot : source_color = vec3(1.0, 0.82, 0.34);
uniform vec3 warm : source_color = vec3(1.0, 0.33, 0.07);
uniform float scale = 2.2;     // cracks per metre
uniform float heat = 1.0;

varying vec3 local;
varying vec3 normal_w;

vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float crack_edge(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float first = 8.0;
	float second = 8.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 d = g + hash3(i + g) - f;
				float l = dot(d, d);
				if (l < first) {
					second = first;
					first = l;
				} else if (l < second) {
					second = l;
				}
			}
		}
	}
	return sqrt(second) - sqrt(first);
}

void vertex() {
	local = VERTEX;
	normal_w = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float edge = crack_edge(local * scale);
	float grain = crack_edge(local * scale * 3.7);
	float glow = (1.0 - smoothstep(0.02, 0.17, edge)) * heat;
	// lit from below by the lava, a little from the sky
	vec3 n = normalize(normal_w);
	float under = clamp(-n.y, 0.0, 1.0);
	vec3 rock = vec3(0.022, 0.012, 0.011) * (0.5 + grain * 1.6 + max(n.y, 0.0) * 1.2)
		+ warm * under * under * 0.12 * heat + warm * (1.0 - smoothstep(0.1, 0.4, edge)) * 0.06;
	float breathe = 0.85 + 0.15 * sin(TIME * 5.0 + local.x * 3.0 + local.y * 2.0);
	vec3 fire = mix(warm * 1.6, hot * 3.0, 1.0 - smoothstep(0.0, 0.07, edge)) * breathe;
	ALBEDO = mix(rock, fire, glow);
}
