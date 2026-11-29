shader_type spatial;
// One cold-gas thruster jet in vacuum (a lathed cone, UV.y 0 at the nozzle, 1
// at the tip): thin, white with a touch of blue, spreading and thinning out
// fast. No combustion, so no orange and no smoke.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D noise : repeat_enable, filter_linear;
uniform float power = 0.0;

void fragment() {
	float s = UV.y;
	float n = texture(noise, vec2(UV.x * 4.0, s * 1.3 - TIME * 9.0)).r;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// The same gas spread over a wider and wider cone.
	float density = 1.0 / pow(1.0 + 2.2 * s, 2.0) * (1.0 - smoothstep(0.6, 1.0, s));
	ALBEDO = mix(vec3(1.0), vec3(0.72, 0.84, 1.0), smoothstep(0.0, 0.5, s)) * 2.4;
	ALPHA = clamp(pow(facing, 1.8) * density * (0.75 + n * 0.5) * power * 1.5, 0.0, 1.0);
}
