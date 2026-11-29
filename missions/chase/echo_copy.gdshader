// A projected copy of the Echo: the same model, see-through, with a cold rim,
// scanlines and slices that jump sideways. `strength` 0..1 is how much the
// player's camera can tell (bosses/Ghost.strength).
shader_type spatial;
render_mode unshaded, blend_mix, depth_prepass_alpha, shadows_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool vertex_colour = false;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform vec3 cold : source_color = vec3(0.45, 0.85, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float slice = floor((view.y + 20.0) * 5.0);
	float beat = floor(TIME * 11.0);
	if (hash(vec2(slice, beat)) > 0.86) {
		view.x += (hash(vec2(beat, slice)) - 0.5) * 0.55 * strength;
	}
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	vec3 base = albedo.rgb * (vertex_colour ? COLOR.rgb : vec3(1.0));
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.8);
	float scan = 0.7 + 0.3 * step(0.5, fract(FRAGCOORD.y / 6.0 - TIME * 3.0));
	float flicker = 0.85 + 0.15 * step(0.2, hash(vec2(floor(TIME * 14.0), 3.0)));
	ALBEDO = mix(base, base * 0.6 + cold * (0.12 + rim * 0.9), strength);
	ALPHA = mix(1.0, (0.28 + rim * 0.55) * scan * flicker, strength);
}
