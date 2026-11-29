shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never;
// The atmosphere glow just outside the limb (a slightly larger shell, drawn
// from the inside).

#include "res://art/space_look.gdshaderinc"

varying vec3 world_normal;
varying vec3 world_pos;

void vertex() {
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
	// 0 at the shell's outline, larger towards the planet's limb
	float depth = clamp(-dot(n, view) * 3.2, 0.0, 1.0);
	float day = smoothstep(-0.3, 0.7, dot(n, SUN_DIR));
	ALBEDO = vec3(0.90, 0.44, 0.26) * depth * depth * day * 0.6;
}
