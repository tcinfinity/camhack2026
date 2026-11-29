shader_type spatial;
// Ultra tyre tracks (RunTracks): a tread pattern pressed into the dirt. The
// ribbons are pulled a little towards the camera so they always draw over the
// road mesh (its 1 m rows cut corners off the bumps under them) without
// floating visibly. Vertices are in world space (RunTracks is top-level).
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_disabled;

uniform vec4 colour : source_color = vec4(0.2, 0.1, 0.06, 0.85);
uniform sampler2D tread : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float pull_m = 0.25;

void vertex() {
	vec3 to_cam = CAMERA_POSITION_WORLD - VERTEX;
	VERTEX += normalize(to_cam) * min(pull_m, length(to_cam) * 0.1);
}

void fragment() {
	vec4 t = texture(tread, UV);
	ALBEDO = colour.rgb;
	ALPHA = colour.a * t.a * COLOR.a;
	ROUGHNESS = 1.0;
}
