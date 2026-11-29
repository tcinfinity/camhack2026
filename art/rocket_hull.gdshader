shader_type spatial;
render_mode unshaded, cull_disabled;
// Hull of the detailed field rocket, lit by the same Sun as the asteroids so
// both look one piece: sun and cool fill, a glossy highlight, a faint fake sky
// reflection, warm rim where the Sun grazes, panel seams and rivets.

#include "res://art/space_look.gdshaderinc"

uniform vec3 paint : source_color = vec3(0.91, 0.90, 0.88);
uniform float roughness = 0.32;
uniform float metallic = 0.1;
uniform float seams = 1.0;       // strength of panel lines and grime
uniform float heat = 0.0;        // glow of the insides of engine bells
uniform float underglow = 0.0;   // light from the burning engines on aft faces

varying vec3 obj_pos;
varying vec3 obj_normal;
varying vec3 world_pos;
varying mat3 to_world;

void vertex() {
	obj_pos = VERTEX;
	obj_normal = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	to_world = mat3(MODEL_MATRIX);
}

float seam(float x, float width) {
	float d = abs(fract(x + 0.5) - 0.5);
	float aa = fwidth(x);
	return 1.0 - smoothstep(width, width + aa, d);
}

void fragment() {
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
	vec3 wn = normalize(to_world * obj_normal);
	bool inside = dot(wn, view) < 0.0;
	if (inside) {
		wn = -wn;
	}

	// panels: ring frames up the body, lengthwise joins around it, rivet rows
	float around = atan(obj_pos.x, obj_pos.z) / TAU;
	float side = 1.0 - smoothstep(0.5, 0.8, abs(normalize(obj_normal).y));
	float lines = max(seam(obj_pos.y / 0.42, 0.012), seam(around * 8.0, 0.008)) * side;
	float rivets = seam(around * 96.0, 0.12) * seam(obj_pos.y / 0.42 + 0.06, 0.016) * side;
	float grime = fbm(vec3(obj_pos.x * 9.0, obj_pos.y * 2.2, obj_pos.z * 9.0));
	float tile = vnoise(floor(vec3(around * 8.0, obj_pos.y / 0.42, 0.0)) * 3.7);
	vec3 albedo = paint * (1.0 - seams * (0.42 * lines + 0.3 * rivets
		+ 0.16 * smoothstep(0.45, 0.8, grime) + 0.07 * tile));

	float sun = max(dot(wn, SUN_DIR), 0.0);
	float wrap = clamp(dot(wn, SUN_DIR) * 0.5 + 0.5, 0.0, 1.0);
	float fill = 0.5 - 0.5 * wn.y;
	vec3 light = SUN_COLOR * (sun * 0.92 + wrap * wrap * 0.12)
		+ vec3(0.07, 0.10, 0.19) + vec3(0.09, 0.06, 0.12) * fill;
	vec3 col = albedo * light * (1.0 - metallic * 0.6);

	// glossy highlight and a soft reflection of the nebula around
	vec3 tint = mix(vec3(1.0), paint, metallic);
	float gloss = mix(180.0, 8.0, roughness);
	vec3 half_dir = normalize(SUN_DIR + view);
	col += SUN_COLOR * tint * pow(max(dot(wn, half_dir), 0.0), gloss) * (1.0 - roughness) * 1.3;
	vec3 r = reflect(-view, wn);
	vec3 sky = mix(vec3(0.03, 0.03, 0.07), vec3(0.16, 0.30, 0.42), smoothstep(-0.3, 0.9, r.y));
	sky += SUN_COLOR * pow(max(dot(r, SUN_DIR), 0.0), 6.0) * 0.7;
	col += sky * tint * metallic * (1.0 - roughness * 0.5);

	// rim, as on the rocks
	float edge = pow(1.0 - clamp(dot(wn, view), 0.0, 1.0), 3.0);
	col += SUN_COLOR * edge * smoothstep(-0.25, 0.6, dot(wn, SUN_DIR)) * 0.8;
	col += vec3(0.20, 0.28, 0.46) * edge * 0.45;

	// engine light
	float aft = clamp(-normalize(obj_normal).y, 0.0, 1.0);
	col += vec3(1.0, 0.36, 0.08) * underglow * aft * 0.22;
	if (inside) {
		float deep = smoothstep(-0.12, 0.26, obj_pos.y);
		col = col * 0.25 + mix(vec3(0.9, 0.22, 0.03), vec3(1.6, 1.25, 0.75), deep * deep) * heat;
	}
	ALBEDO = col;
}
