shader_type spatial;
// The ash cloud around the feed (CB-005): rolling dark smoke with thin gaps.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 dark : source_color = vec3(0.10, 0.075, 0.075);
uniform vec3 lit : source_color = vec3(0.38, 0.19, 0.13);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float soft_m = 7.0;       // fades in over this depth, so no hard edge on the ground

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * vec2(7.0, 4.5);
	float n = noise(p + vec2(TIME * 0.9, -TIME * 0.25)) * 0.6
		+ noise(p * 2.4 - vec2(TIME * 1.4, TIME * 0.4)) * 0.4;
	float edge = smoothstep(0.0, 0.15, UV.y) * smoothstep(0.0, 0.15, 1.0 - UV.y);
	float raw = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float behind = -seen.z / seen.w + VERTEX.z;
	ALBEDO = mix(dark, lit, n);
	ALPHA = amount * edge * clamp(0.72 + n * 0.45, 0.0, 0.97) * smoothstep(0.0, soft_m, behind);
}
