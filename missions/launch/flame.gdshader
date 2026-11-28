shader_type spatial;
// The solid-looking core of a rocket exhaust: a lathed plume (UV.y 0 at the
// nozzle, 1 at the tip) with flickering noise and shock diamonds. Additive and
// over-bright, so the environment's glow blooms it.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D noise : repeat_enable, filter_linear;
uniform float power = 0.0;
uniform vec3 core : source_color = vec3(1.0, 0.95, 0.82);
uniform vec3 edge : source_color = vec3(1.0, 0.42, 0.10);

void fragment() {
	float s = UV.y;
	float n = texture(noise, vec2(UV.x * 3.0, s * 1.6 - TIME * 3.7)).r;
	float n2 = texture(noise, vec2(UV.x * 5.0 + 0.4, s * 3.1 - TIME * 6.1)).r;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float body = pow(facing, 1.6);
	float fade = (1.0 - smoothstep(0.35, 1.0, s + (n - 0.5) * 0.5)) * smoothstep(0.0, 0.04, s);
	float diamonds = 1.0 + 0.9 * pow(abs(sin(s * PI * 6.0)), 10.0) * (1.0 - smoothstep(0.1, 0.55, s));
	vec3 col = mix(core, edge, smoothstep(0.05, 0.55, s + (n2 - 0.5) * 0.3));
	ALBEDO = col * (4.2 - 2.8 * s) * diamonds;
	ALPHA = clamp(body * fade * (0.55 + n * 0.9) * power, 0.0, 1.0);
}
