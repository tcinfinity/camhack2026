shader_type spatial;
// Heat shimmer: a quad well ahead of the camera that wobbles what is behind it,
// strongest in a low band. It draws before other transparent things.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.0032;

void fragment() {
	float band = smoothstep(0.0, 0.35, UV.y) * (1.0 - smoothstep(0.75, 1.0, UV.y));
	float wave = sin(UV.y * 130.0 - TIME * 7.0 + sin(UV.x * 23.0 + TIME * 1.7) * 2.0)
		+ 0.6 * sin(UV.y * 57.0 - TIME * 4.3 + UV.x * 41.0);
	vec2 offset = vec2(wave * strength * band, wave * strength * 0.3 * band);
	ALBEDO = textureLod(screen, SCREEN_UV + offset, 0.0).rgb;
	ALPHA = clamp(band * 2.0, 0.0, 1.0);
}
