shader_type spatial;
render_mode unshaded;
// Asteroid rock, lit by its own Sun so it looks the same in any scene:
// fractal surface detail (colour, normal, roughness), crater shading from the
// mesh (COLOR.r), warm sunlit rim, cool fill, faint mineral veins, depth haze.

#include "res://art/space_look.gdshaderinc"

uniform vec3 rock_dark : source_color = vec3(0.13, 0.11, 0.11);
uniform vec3 rock_light : source_color = vec3(0.47, 0.40, 0.34);
uniform vec3 vein_color : source_color = vec3(0.25, 0.92, 0.86);
uniform vec3 haze_color : source_color = vec3(0.07, 0.08, 0.15);
uniform float haze_start = 35.0;
uniform float haze_end = 280.0;
uniform float brightness = 1.0;

varying vec3 obj_pos;
varying vec3 obj_normal;
varying vec3 world_pos;
varying mat3 to_world;
varying float cavity;

void vertex() {
	obj_pos = VERTEX;
	obj_normal = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	to_world = mat3(MODEL_MATRIX);
	cavity = COLOR.r;
}

float height(vec3 p) {
	// lumps and pitting at two scales
	float pits = smoothstep(0.62, 0.85, vnoise(p * 19.0));
	return fbm(p * 6.0) - 0.35 * pits;
}

void fragment() {
	float h = height(obj_pos);
	const float STEP = 0.02;
	vec3 grad = vec3(height(obj_pos + vec3(STEP, 0, 0)), height(obj_pos + vec3(0, STEP, 0)),
		height(obj_pos + vec3(0, 0, STEP))) - vec3(h);
	vec3 n = normalize(obj_normal);
	grad -= n * dot(grad, n);
	n = normalize(n - grad * 3.2);
	vec3 wn = normalize(to_world * n);
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);

	float strata = fbm(obj_pos * 2.6);
	vec3 albedo = mix(rock_dark, rock_light, smoothstep(0.3, 0.72, strata));
	albedo *= 0.72 + 0.56 * vnoise(obj_pos * 34.0);   // grain
	float ao = mix(0.35, 1.0, cavity) * (0.75 + 0.25 * smoothstep(0.2, 0.6, h));

	float sun = max(dot(wn, SUN_DIR), 0.0);
	float fill = 0.5 - 0.5 * wn.y;
	vec3 col = albedo * ao * (SUN_COLOR * sun * 2.1 + vec3(0.10, 0.12, 0.20) + vec3(0.10, 0.08, 0.14) * fill);

	// glints on the smoother patches
	float rough = smoothstep(0.35, 0.65, vnoise(obj_pos * 4.0));
	vec3 half_dir = normalize(SUN_DIR + view);
	col += SUN_COLOR * pow(max(dot(wn, half_dir), 0.0), 40.0) * (1.0 - rough) * 0.25 * sun;

	// rim: warm where the Sun grazes it, a thin cool edge everywhere so the
	// silhouette still reads on a poor camera
	float edge = pow(1.0 - clamp(dot(wn, view), 0.0, 1.0), 3.0);
	col += SUN_COLOR * edge * smoothstep(-0.25, 0.6, dot(wn, SUN_DIR)) * 0.85;
	col += vec3(0.20, 0.28, 0.46) * edge * 0.55;

	// mineral veins
	float ridge = 1.0 - abs(fbm(obj_pos * 3.4 + 11.0) * 2.0 - 1.0);
	float patches = smoothstep(0.52, 0.66, vnoise(obj_pos * 2.1 + 4.0));
	col += vein_color * smoothstep(0.93, 0.995, ridge) * patches * 0.75;

	float haze = smoothstep(haze_start, haze_end, distance(CAMERA_POSITION_WORLD, world_pos));
	ALBEDO = mix(col * brightness, haze_color, haze * 0.9);
}
