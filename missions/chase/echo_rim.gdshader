// A warm rim of light round the real Echo, so its dark hide stands out from
// the dark ground. Drawn over its own materials (material_overlay).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 colour : source_color = vec3(1.0, 0.66, 0.46);
uniform float strength = 1.45;
uniform float width = 2.3;   // higher is a thinner rim

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = colour * strength * pow(1.0 - facing, width);
}
