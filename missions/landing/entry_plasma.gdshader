shader_type spatial;
// One layer of the entry plasma sheath (EntryPlasma): a shell round the heat
// shield, UV.y running from the nose (0) back to the tail (1). Streaks of noise
// stream backwards, the silhouette glows (so it reads as an envelope of gas,
// not a disc) and the tail breaks up into tongues. Owner: E.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 hot : source_color = vec3(1.0, 0.92, 0.75);
uniform vec3 mid : source_color = vec3(1.0, 0.48, 0.12);
uniform vec3 cool : source_color = vec3(0.75, 0.12, 0.18);
uniform float power = 0.0;     // 0 cold .. 1 peak heating (times the flicker)
uniform float clock = 0.0;     // seconds, from the mission (so captures match)
uniform float stream = 2.2;    // how fast the streaks run back
uniform float gain = 1.0;

void vertex() {
	float n = textureLod(noise, vec2(UV.x * 3.0, UV.y * 0.8 - clock * stream * 0.7), 0.0).r;
	VERTEX += NORMAL * (n - 0.5) * 1.1 * UV.y;
}

void fragment() {
	float streak = texture(noise, vec2(UV.x * 7.0, UV.y * 0.55 - clock * stream)).r;
	float curl = texture(noise, vec2(UV.x * 3.0 + clock * 0.13, UV.y * 1.7 - clock * stream * 1.4)).r;
	float flame = smoothstep(0.32, 0.72, streak * 0.65 + curl * 0.35);
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, 1.6);
	float nose = 1.0 - smoothstep(0.0, 0.32, UV.y);
	float body = pow(1.0 - UV.y, 1.3);
	float tongues = mix(1.0, flame * 1.7, smoothstep(0.1, 0.6, UV.y));
	float a = body * tongues * (0.10 + 0.9 * rim + 0.45 * nose) * (0.55 + 0.75 * flame);
	vec3 col = mix(mid, cool, smoothstep(0.3, 0.85, UV.y));
	col = mix(col, hot, clamp(nose * (0.5 + flame) + rim * nose, 0.0, 1.0));
	ALBEDO = col * (1.0 + nose * 1.2) * gain;
	ALPHA = clamp(a * power, 0.0, 1.0) * smoothstep(0.0, 0.28, facing + nose * 0.15);   // no hard outline
}
