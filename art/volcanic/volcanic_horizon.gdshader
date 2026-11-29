shader_type spatial;
// VolcanicHorizon's ridges and volcanoes: black rock fading into the ash haze
// towards its foot and with distance (UV.y: the share of haze), lava running
// down the volcanoes' flanks from glowing craters (UV2.x 1 on a volcano, UV2.y
// 0 at its foot .. 1 at the rim; UV.x metres along the ring). Beyond the depth
// fog, so fog-free. energy / core / detail per graphics quality (LavaFX).
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 rock : source_color = vec3(0.07, 0.04, 0.04);
uniform vec3 haze : source_color = vec3(0.4, 0.13, 0.07);
uniform vec3 hot : source_color = vec3(1.0, 0.82, 0.34);
uniform vec3 warm : source_color = vec3(1.0, 0.33, 0.07);
uniform float energy = 2.9;
uniform float core = 1.0;
uniform int detail = 2;

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

void fragment() {
	vec3 col = mix(rock, haze, UV.y);
	float on = UV2.x;
	float up = UV2.y;
	if (on > 0.5) {
		// lava streams from the rim, each reaching its own way down
		float x = UV.x / 22.0 + sin(up * 9.0 + floor(UV.x / 22.0)) * 0.12;
		float id = floor(x);
		float reach = mix(0.25, 0.85, hash(id));
		float lane = 1.0 - smoothstep(0.05, 0.16, abs(fract(x) - 0.5));
		float stream = lane * smoothstep(reach - 0.05, reach + 0.1, up) * step(0.35, hash(id + 7.0));
		float pulse = 0.8 + 0.2 * sin(TIME * 2.0 - up * 14.0 + id);
		float crater = smoothstep(0.93, 0.99, up);
		float heat = max(stream * pulse * mix(0.55, 1.0, up), crater);
		vec3 lava = mix(warm, hot, up * up) * energy * (0.75 + 0.25 * min(core, 1.0));
		// the rock round the streams and the rim glows dull red
		vec3 red = vec3(warm.r, warm.g * 0.35, warm.b * 0.2) * 0.5 * (energy / 2.9);
		col += red * smoothstep(0.6, 1.0, up) * (1.0 - UV.y);
		col = mix(col, lava, heat * (1.0 - UV.y * 0.55));
	}
	ALBEDO = col;
}
