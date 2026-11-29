shader_type spatial;
// Heat haze around the engines: the opaque scene behind the quad, wobbled by
// rising noise. Drawn before the smoke and flame (render priority), which the
// screen texture does not contain.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D noise : repeat_enable, filter_linear;
uniform float power = 0.0;

void fragment() {
	vec2 uv = UV * vec2(1.1, 0.9) + vec2(0.0, TIME * 0.55);
	vec2 off = vec2(texture(noise, uv).r, texture(noise, uv * 1.7 + 0.37).r) - 0.5;
	float m = 1.0 - smoothstep(0.12, 0.5, length((UV - 0.5) * vec2(1.0, 0.9)));
	ALBEDO = texture(screen, SCREEN_UV + off * 0.007 * m * power).rgb;
	ALPHA = m * clamp(power * 4.0, 0.0, 1.0);
}
