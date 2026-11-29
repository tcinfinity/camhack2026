shader_type spatial;
render_mode unshaded;
// Mars seen from space: rust plains, dark albedo regions, craters, polar cap,
// day/night line and a thin dusty limb.

#include "res://art/space_look.gdshaderinc"

uniform vec3 rust : source_color = vec3(0.70, 0.33, 0.17);
uniform vec3 ochre : source_color = vec3(0.86, 0.55, 0.31);
uniform vec3 basalt : source_color = vec3(0.30, 0.17, 0.14);
uniform vec3 ice : source_color = vec3(0.93, 0.91, 0.88);

varying vec3 obj_dir;
varying vec3 world_normal;
varying vec3 world_pos;

void vertex() {
	obj_dir = normalize(VERTEX);
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = obj_dir;
	vec3 warp = vec3(fbm(d * 3.0), fbm(d * 3.0 + 5.0), fbm(d * 3.0 + 9.0)) - 0.5;
	vec3 col = mix(rust, ochre, smoothstep(0.38, 0.66, fbm(d * 5.0 + warp * 2.0)));
	col = mix(col, basalt, smoothstep(0.52, 0.66, fbm(d * 2.4 + warp * 3.0 + 2.0)) * 0.85);
	col *= 0.82 + 0.36 * fbm(d * 26.0);
	float crater = smoothstep(0.74, 0.9, vnoise(d * 17.0 + warp));
	col *= 1.0 - 0.28 * crater;
	col = mix(col, ice, smoothstep(0.86, 0.9, d.y + 0.05 * fbm(d * 12.0)));

	vec3 n = normalize(world_normal);
	float sun = dot(n, SUN_DIR);
	vec3 lit = col * (SUN_COLOR * smoothstep(-0.12, 0.9, sun) * 1.35 + vec3(0.025, 0.025, 0.04));
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
	float limb = pow(1.0 - clamp(dot(n, view), 0.0, 1.0), 2.5);
	lit += vec3(0.95, 0.52, 0.32) * limb * smoothstep(-0.2, 0.5, sun) * 0.8;
	ALBEDO = lit;
}
