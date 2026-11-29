shader_type spatial;
// The splash Earth's cloud deck: a shell just above the ground. White in
// sunlight, peach at the terminator, faintly moonlit at night. Its cover is
// earth_clouds() from earth_common.gdshaderinc, the same field the ground
// darkens under, so shadows line up. Owner: A.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

#include "res://fx/earth_common.gdshaderinc"

uniform vec3 sun_dir = vec3(0.92, 0.12, -0.38);
uniform int terrain_octaves : hint_range(3, 9) = 7;  // the graphics quality sets it

varying vec3 obj;

void vertex() {
	obj = VERTEX;
}

void fragment() {
	vec3 p = normalize(obj);
	vec3 n_world = normalize(mat3(MODEL_MATRIX) * p);
	float cover = earth_clouds(p, TIME, terrain_octaves);
	if (cover < 0.004) {
		discard;
	}
	float mu = dot(n_world, normalize(sun_dir));
	float lit = smoothstep(-0.10, 0.12, mu);
	float tex = 0.8 + 0.32 * e_fbm(p * 25.0, 3);  // billows inside the deck
	vec3 day = vec3(0.92, 0.93, 0.96) * earth_sun_color(mu) * (1.15 * max(mu * 0.8 + 0.2, 0.0) * lit * tex);
	vec3 night = vec3(0.0045, 0.0055, 0.009);
	ALBEDO = day + night * (1.0 - lit);
	ALPHA = cover * 0.96;
}
