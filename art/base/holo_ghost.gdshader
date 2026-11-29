shader_type spatial;
// The holographic preview of a building not yet built: a cyan ghost with rising
// scan lines, a brighter sweep, bright edges and a faint flicker.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.435, 0.89, 0.91);

varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float lines = step(0.55, fract(height * 2.1 - TIME * 1.6));
	float sweep = smoothstep(0.86, 1.0, fract(height * 0.07 - TIME * 0.5));
	float flicker = 0.86 + 0.14 * sin(TIME * 19.0) * sin(TIME * 5.3);
	ALBEDO = tint;
	ALPHA = clamp((0.07 + 0.3 * rim + 0.1 * lines + 0.4 * sweep) * flicker, 0.0, 1.0);
}
