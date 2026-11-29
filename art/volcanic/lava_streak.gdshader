shader_type spatial;
// The bright streak a falling lava bomb draws behind it: white-hot at the head,
// cooling to orange and fading down a tapering tail. Additive, HDR, no fog.
// The quad's UV.y runs 0 at the head .. 1 at the tail.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 hot : source_color = vec3(1.0, 0.86, 0.45);
uniform vec3 warm : source_color = vec3(1.0, 0.36, 0.06);
uniform float energy = 2.9;
uniform float core = 1.0;
uniform int detail = 2;
uniform float fade = 1.0;

void fragment() {
	float along = UV.y;
	float across = abs(UV.x - 0.5) * 2.0;
	float width = mix(1.0, 0.3, along);
	float body = 1.0 - smoothstep(0.0, width, across);
	float tail = pow(1.0 - along, 1.5) * smoothstep(0.0, 0.04, along + 0.02);
	// flicker running down the tail (Medium up)
	float flick = detail >= 1 ? 0.85 + 0.15 * sin(along * 30.0 - TIME * 24.0) : 1.0;
	vec3 white = mix(hot, vec3(1.0, 0.97, 0.9), 0.5 * min(core, 1.0));
	vec3 col = mix(warm, white, pow(1.0 - along, 0.9) * (1.0 - across * 0.5));
	ALBEDO = col * energy * 1.25 * body * body * tail * flick * fade;
}
