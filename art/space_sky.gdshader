shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled;
// Deep-space backdrop on a large shell: near-black, a faint nebula band with
// dust lanes, and small stars.

#include "res://art/space_look.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.012, 0.016, 0.040);
uniform vec3 teal : source_color = vec3(0.07, 0.25, 0.32);
uniform vec3 violet : source_color = vec3(0.22, 0.10, 0.28);
uniform vec3 ember : source_color = vec3(0.45, 0.22, 0.12);

varying vec3 dir;

void vertex() {
	dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(dir);
	vec3 warp = vec3(fbm(d * 2.0), fbm(d * 2.0 + 4.0), fbm(d * 2.0 + 8.0)) - 0.5;
	float band = exp(-pow((d.y - 0.28 * d.x - 0.08) * 2.8, 2.0));
	float cloud = smoothstep(0.38, 0.8, fbm(d * 3.2 + warp * 2.5));
	vec3 tint = mix(teal, violet, smoothstep(0.38, 0.62, fbm(d * 1.6 + 3.0)));
	vec3 col = deep + tint * cloud * (0.25 + 0.75 * band);
	col += ember * band * smoothstep(0.55, 0.82, fbm(d * 5.0 + warp * 3.0 + 7.0)) * 0.45;
	col *= 1.0 - 0.6 * band * smoothstep(0.5, 0.7, fbm(d * 7.0 + warp * 4.0));
	vec3 cell = floor(d * 230.0);
	float star = step(0.9965, hash13(cell));
	col += vec3(0.75, 0.82, 1.0) * star * hash13(cell + 3.0)
		* (1.0 - smoothstep(0.1, 0.5, length(fract(d * 230.0) - 0.5)));
	ALBEDO = col;
}
