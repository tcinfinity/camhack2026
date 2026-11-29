shader_type spatial;
// The splash's Earth, mostly at night: NASA's Blue Marble (the ground by day)
// and Black Marble (the city lights) from art/earth/, lit by hand from sun_dir.
// Oceans from the water mask with pale shelves along the coasts and a sun glint,
// the shadows of the cloud deck, a reddened dawn terminator, moonlit ground and
// warm city lights on the night side, dimmed under cloud. The clouds
// (earth_clouds.gdshader) and the air (earth_atmosphere.gdshader) are shells
// around it; the shared fields are in earth_common.gdshaderinc. Owner: A.
render_mode unshaded;

#include "res://fx/earth_common.gdshaderinc"

// Equirectangular, longitude 0 at +Z, east towards +X, north up.
uniform sampler2D day_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// r: city lights (stored with gamma), g: water.
uniform sampler2D lights_water : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sun_dir = vec3(0.92, 0.12, -0.38);
uniform int terrain_octaves : hint_range(3, 9) = 7;  // the graphics quality sets it
// Blue Marble is brightened for print; this brings it to the ground's albedo.
uniform float albedo_scale = 0.45;

varying vec3 obj;
varying vec3 world_pos;

void vertex() {
	obj = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = normalize(obj);
	mat3 to_world = mat3(MODEL_MATRIX);
	vec3 n_world = normalize(to_world * p);
	vec3 L = normalize(sun_dir);
	vec3 V = normalize(INV_VIEW_MATRIX[3].xyz - world_pos);

	// The maps, with gradients that do not jump at the date line.
	vec2 uv = vec2(atan(p.x, p.z) / TAU + 0.5, 0.5 - asin(clamp(p.y, -1.0, 1.0)) / PI);
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	dx.x -= round(dx.x);
	dy.x -= round(dy.x);
	vec3 photo = textureGrad(day_map, uv, dx, dy).rgb;
	vec2 lw = textureGrad(lights_water, uv, dx, dy).rg;
	float open_sea = textureLod(lights_water, uv, 6.0).g;   // blurred: low near coasts
	float sea = smoothstep(0.3, 0.7, lw.y);

	vec3 ocean = mix(vec3(0.010, 0.050, 0.075), vec3(0.003, 0.012, 0.038), smoothstep(0.55, 0.95, open_sea));
	vec3 albedo = mix(photo * albedo_scale, ocean, sea);

	// Day side, under the cloud shadows.
	float mu = dot(n_world, L);
	float lit = smoothstep(-0.06, 0.10, mu);
	vec3 sun = earth_sun_color(mu);
	vec3 l_obj = normalize(transpose(to_world) * L);
	float shadow = earth_clouds(normalize(p + l_obj * 0.015), TIME, terrain_octaves);
	float cloud_here = earth_clouds(p, TIME, terrain_octaves);
	vec3 day = albedo * sun * (3.0 * max(mu, 0.0) * lit) * (1.0 - 0.55 * shadow);
	float nh = max(dot(n_world, normalize(L + V)), 0.0);
	float glint = (pow(nh, 160.0) * 1.6 + pow(nh, 24.0) * 0.08) * sea * lit * (1.0 - 0.9 * shadow);
	day += sun * glint;

	// Night side: moonlit ground and the city lights.
	vec3 night = albedo * vec3(0.028, 0.034, 0.055);
	vec3 lamp = mix(vec3(1.0, 0.50, 0.18), vec3(1.0, 0.82, 0.58), smoothstep(0.4, 0.9, lw.x));
	night += lamp * pow(lw.x, 2.2) * (1.0 - sea) * 3.0 * (1.0 - 0.85 * cloud_here);
	float dark = 1.0 - smoothstep(-0.12, 0.06, mu);

	vec3 col = day + night * dark;
	float edge = smoothstep(-0.12, 0.02, mu) * (1.0 - smoothstep(0.02, 0.25, mu));
	col += vec3(1.0, 0.40, 0.15) * edge * 0.04;
	ALBEDO = col;
}
