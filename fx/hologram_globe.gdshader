shader_type spatial;
// Holographic Mars for the site globe (CB-001 §5.1): fresnel edge glow, a
// lat/lon grid, terrain contours, screen-space scanlines and a slight flicker,
// cyan with amber highlands; explored sites glow amber. Owner: A.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec3 cyan : source_color = vec3(0.435, 0.890, 0.910);   // #6FE3E8
uniform vec3 amber : source_color = vec3(1.0, 0.769, 0.420);    // #FFC46B
uniform float intensity = 1.0;
uniform vec4 site_dir[4];      // xyz: object-space unit vector; w unused
uniform float site_glow[4];    // explored 0..1
uniform float site_dim[4];     // 1 = locked (a darker patch)

varying vec3 obj;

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
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	obj = normalize(VERTEX);
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 2.6);

	// Lat/lon grid every 15 degrees.
	float lat = asin(clamp(obj.y, -1.0, 1.0));
	float lon = atan(obj.x, obj.z);
	float step_r = radians(15.0);
	float gl = abs(fract(lat / step_r + 0.5) - 0.5) * step_r;
	float gn = abs(fract(lon / step_r + 0.5) - 0.5) * step_r * cos(lat);
	float grid = (1.0 - smoothstep(0.0, 0.006, gl)) + (1.0 - smoothstep(0.0, 0.006, gn));

	// Terrain: highlands filled faintly amber, contour lines cyan.
	float h = fbm(obj * 2.6 + vec3(3.1, 1.7, 0.4));
	float highland = smoothstep(0.52, 0.6, h);
	// Contour lines where h crosses a multiple of 1/9 (fract near 0 or 1).
	float c = fract(h * 9.0);
	float contour = 0.5 * (1.0 - smoothstep(0.0, 0.06, min(c, 1.0 - c)));

	vec3 col = cyan * (0.012 + 0.22 * grid + 0.16 * contour) + amber * 0.07 * highland;
	col += cyan * fresnel * 1.1;

	// Explored sites glow amber; locked ones sit in a darker patch.
	float dim = 0.0;
	for (int i = 0; i < 4; i++) {
		float d = distance(obj, site_dir[i].xyz);
		col += amber * site_glow[i] * (1.0 - smoothstep(0.0, 0.32, d)) * 0.55;
		dim = max(dim, site_dim[i] * (1.0 - smoothstep(0.08, 0.28, d)));
	}
	col *= 1.0 - 0.55 * dim;

	// Screen-space scanlines and a slight flicker.
	float scan = 0.82 + 0.18 * step(0.5, fract(FRAGCOORD.y / 3.0));
	float flicker = 0.93 + 0.07 * noise(vec3(TIME * 11.0, 0.0, 0.0));
	// The far side shows through faintly, as a hologram should.
	float side = FRONT_FACING ? 1.0 : 0.22;
	ALBEDO = col * scan * flicker * intensity * side;
}
