shader_type spatial;
// One layer of a descent engine's exhaust (LanderEngines): a lathed plume, UV.y
// 0 at the nozzle and 1 at the tip. The flame wobbles, tears into tongues
// towards the tip, glows blue at the throat and has shock diamonds; it fades at
// the silhouette, so the layers read as a volume and not as cones.
// Premultiplied alpha: `cover` 0 is pure glow, 1 is opaque fire that still
// shows over the bright ground. Owner: E.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 hot : source_color = vec3(1.0, 0.97, 0.88);
uniform vec3 cool : source_color = vec3(1.0, 0.35, 0.06);
uniform float power = 0.0;
uniform float cover = 0.5;
uniform float clock = 0.0;
uniform float wobble = 0.03;   // metres the flame flaps at its tip

void vertex() {
	float n = textureLod(noise, vec2(UV.x * 2.0 + clock * 0.4, UV.y * 1.2 - clock * 3.1), 0.0).r;
	float m = textureLod(noise, vec2(UV.x * 4.0, UV.y * 2.4 - clock * 5.3), 0.0).r;
	VERTEX.xz *= 1.0 + (n - 0.5) * 1.4 * UV.y + (m - 0.5) * 0.6 * UV.y;
	VERTEX.xz += vec2(n - 0.5, m - 0.5) * wobble * UV.y * UV.y * 6.0;
}

void fragment() {
	float s = UV.y;
	float n = texture(noise, vec2(UV.x * 3.0, s * 1.1 - clock * 2.6)).r;
	float n2 = texture(noise, vec2(UV.x * 7.0 + 0.4, s * 2.3 - clock * 4.7)).r;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float soft = pow(facing, 1.8);
	float tear = smoothstep(0.28, 0.72, n * 0.6 + n2 * 0.4);
	float fade = (1.0 - smoothstep(0.25, 1.0, s + (n - 0.5) * 0.7)) * smoothstep(0.0, 0.03, s);
	float a = clamp(soft * fade * mix(1.0, tear * 1.8, smoothstep(0.1, 0.7, s)) * power, 0.0, 1.0);
	float diamonds = 1.0 + 0.8 * pow(abs(sin(s * PI * 7.0 - clock * 2.0)), 12.0) * (1.0 - smoothstep(0.1, 0.5, s));
	vec3 col = mix(hot, cool, smoothstep(0.08, 0.6, s + (n2 - 0.5) * 0.4));
	col = mix(vec3(0.45, 0.62, 1.0), col, smoothstep(0.0, 0.14, s));   // blue at the throat
	ALBEDO = col * a * diamonds * (2.2 - 1.2 * s);
	ALPHA = a * cover;
}
