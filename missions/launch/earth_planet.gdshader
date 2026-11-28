shader_type spatial;
// The Earth seen from the second stage (CB-002 §1.2): oceans with a sun glint,
// land and cloud from one seamless noise texture sampled in object space (so no
// pinched poles), a dawn terminator and haze towards the limb. Unshaded: it
// carries its own sun so the look does not depend on the scene's lights.
render_mode unshaded, fog_disabled, shadows_disabled;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_dir = vec3(0.8, 0.12, -0.59);
uniform float radius = 2000.0;

varying vec3 object_pos;
varying vec3 world_normal;
varying vec3 to_camera;

void vertex() {
	object_pos = VERTEX;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	to_camera = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float tri(vec3 p, vec3 w) {
	return texture(noise, p.yz).r * w.x + texture(noise, p.zx).r * w.y + texture(noise, p.xy).r * w.z;
}

void fragment() {
	vec3 w = pow(abs(normalize(object_pos)), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec3 p = object_pos / radius;
	vec3 n = normalize(world_normal);
	vec3 v = normalize(to_camera);
	vec3 sun = normalize(sun_dir);

	float shape = tri(p * 1.3, w) * 0.68 + tri(p * 4.7 + 0.31, w) * 0.24 + tri(p * 17.0, w) * 0.08;
	float land = smoothstep(0.515, 0.535, shape);
	float relief = tri(p * 9.0 + 0.7, w);
	vec3 ground = mix(vec3(0.055, 0.12, 0.045), vec3(0.30, 0.22, 0.12), smoothstep(0.42, 0.68, relief));
	vec3 ocean = mix(vec3(0.008, 0.035, 0.095), vec3(0.02, 0.10, 0.17), smoothstep(0.46, 0.515, shape));
	vec3 surface = mix(ocean, ground, land);

	float c = tri(p * 3.1 + 0.57, w) * 0.55 + tri(p * 11.0 + 0.13, w) * 0.3 + tri(p * 31.0, w) * 0.15;
	float cloud = smoothstep(0.5, 0.72, c);

	float day = dot(n, sun);
	float lit = smoothstep(-0.08, 0.35, day);
	// Low sun: the light on the surface and cloud tops turns orange.
	vec3 sunlight = mix(vec3(1.25, 0.55, 0.28), vec3(1.15, 1.1, 1.02), smoothstep(0.02, 0.45, day));
	float glint = pow(max(dot(reflect(-sun, n), v), 0.0), 90.0) * (1.0 - land) * (1.0 - cloud);

	vec3 col = surface * (0.12 + sunlight * lit);
	col += sunlight * glint * 1.8 * lit;
	col = mix(col, vec3(0.80, 0.82, 0.86) * (0.05 + sunlight * lit * 0.85), cloud * 0.92);
	// Towns on the night side.
	col += vec3(1.0, 0.68, 0.3) * land * (1.0 - smoothstep(-0.16, -0.04, day)) * (1.0 - cloud)
			* smoothstep(0.72, 0.8, tri(p * 97.0, w)) * 1.4;
	// Air thickens towards the limb.
	float grazing = 1.0 - max(dot(n, v), 0.0);
	col = mix(col, vec3(0.20, 0.45, 0.95) * (0.06 + lit), pow(grazing, 3.0) * 0.85);
	ALBEDO = col;
}
