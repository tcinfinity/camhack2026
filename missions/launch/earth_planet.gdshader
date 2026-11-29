shader_type spatial;
// The Earth seen from the second stage (CB-002 §1.2): NASA's Blue Marble (the
// ground by day) and Black Marble (the city lights) wrapped on the globe, from
// art/earth/. Up close, where one texel spans many pixels, fine fbm breaks the
// ground into fields and the water mask into fractal coasts. On top: shelves
// and deep ocean from the blurred water mask, Arctic pack ice, the shadows of
// the cloud shell (earth_clouds.gdshader), a soft terminator with a warm dawn
// band, a sun glint on the water only, city lights on the night side (dimmed
// under cloud), and haze thickening to the limb. Unshaded: it carries its own
// sun so the look does not depend on the scene's lights. EarthOrbitWorld sets
// the maps, the octaves and the switches from the graphics quality. Owner: E.
render_mode unshaded, fog_disabled, shadows_disabled;

#include "res://missions/launch/earth_look.gdshaderinc"

// Equirectangular, longitude 0 at +Z, east towards +X, north up (EarthMap's).
uniform sampler2D day_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// r: city lights (stored with gamma), g: water.
uniform sampler2D lights_water : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sun_dir = vec3(0.8, 0.12, -0.59);
uniform float radius = 2000.0;
// Most octaves of ground detail, near the camera (fewer far away).
uniform int octaves = 9;
// Low quality: no cloud shell, the cloud is drawn on the ground instead.
uniform bool inline_clouds = false;
uniform bool cloud_shadow = true;
uniform int cloud_octaves = 7;
// The cloud shell's height over the ground, as a share of the radius.
uniform float cloud_height = 0.0015;
// Blue Marble is brightened for print; this brings it to the ground's albedo.
uniform float albedo_scale = 0.5;
uniform float exposure = 1.5;

const float TEXEL = 0.00077;   // one texel of the 8192-wide map on the unit globe

varying vec3 object_pos;

void vertex() {
	object_pos = VERTEX;
}

void fragment() {
	vec3 g = normalize(object_pos);
	mat3 turn = mat3(MODEL_MATRIX);
	vec3 n = normalize(turn * g);
	vec3 v = normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(object_pos, 1.0)).xyz);
	vec3 sun = normalize(sun_dir);
	vec3 sun_o = normalize(transpose(turn) * sun);   // the globe only turns
	float day = dot(g, sun_o);
	// One pixel on the unit globe.
	float fw = max(length(fwidth(object_pos)) / radius, 1e-6);

	// --- The maps, with gradients that do not jump at the date line ----------
	vec2 uv = vec2(atan(g.x, g.z) / TAU + 0.5, 0.5 - asin(clamp(g.y, -1.0, 1.0)) / PI);
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	dx.x -= round(dx.x);
	dy.x -= round(dy.x);
	vec3 photo = textureGrad(day_map, uv, dx, dy).rgb;
	vec2 lw = textureGrad(lights_water, uv, dx, dy).rg;
	float open_sea = textureLod(lights_water, uv, 6.0).g;   // blurred: low near coasts

	// --- Below a texel: fields, forest and fractal coasts -----------------------
	float close = 1.0 - smoothstep(0.4, 1.2, fw / TEXEL);
	float detail = 0.0;
	if (close > 0.0) {
		detail = earth_fbm(g * 2600.0, max(octaves - 3, 2), fw * 2600.0) * close;
	}
	float sea = smoothstep(0.30, 0.70, lw.y + detail * 1.1);
	float vary = earth_fbm(g * 8.0 + 3.3, 4, fw * 8.0);
	// Pack ice round the North Pole (the map has none).
	float pack = smoothstep(0.955, 0.975, g.y + vary * 0.03) * sea;

	vec3 ground = photo * albedo_scale * (1.0 + detail * 0.9);
	vec3 ocean = mix(vec3(0.012, 0.062, 0.095), vec3(0.003, 0.016, 0.050), smoothstep(0.55, 0.95, open_sea + vary * 0.2));
	ocean = mix(ocean, ocean * vec3(0.85, 0.95, 1.05), smoothstep(0.6, 0.9, abs(g.y)));
	vec3 surface = mix(ground, ocean, sea);
	surface = mix(surface, vec3(0.75, 0.79, 0.84), pack);
	float water = sea * (1.0 - pack);

	// --- Cloud: its shadow, or (Low) the cloud itself -------------------------
	float cloud = 0.0;
	float shade = 1.0;
	if (inline_clouds) {
		cloud = earth_cloud_crisp(g, TIME, cloud_octaves, fw);
	} else if (cloud_shadow && day > -0.1) {
		// Where the sunbeam to this point passes through the cloud deck.
		vec3 gs = normalize(g + sun_o * cloud_height / max(day, 0.12));
		shade = 1.0 - 0.6 * earth_cloud_crisp(gs, TIME, max(cloud_octaves - 2, 2), fw);
	}

	// --- Light ----------------------------------------------------------------
	// Soft wrap round the terminator, with some true falloff.
	float diffuse = mix(smoothstep(-0.08, 0.36, day), clamp(day * 1.6, 0.0, 1.0), 0.3);
	vec3 sunlight = earth_sunlight(day);
	float skylight = mix(0.003, 0.05, smoothstep(-0.2, 0.05, day));
	vec3 col = surface * (skylight * vec3(0.6, 0.75, 1.0) + sunlight * diffuse * shade * exposure);
	// The dawn band: the ground in the twilight glows faintly warm.
	col += surface * vec3(0.55, 0.22, 0.08) * earth_bell(day / 0.07) * 0.35;

	// Sun on the water: a sharp glint in a wider sheen, broken up by the swell.
	vec3 half_way = normalize(sun + v);
	float nh = max(dot(n, half_way), 0.0);
	float swell = earth_fbm(g * 260.0, 3, fw * 260.0);
	float glint = (pow(nh, 500.0) * 7.0 + pow(nh, 70.0) * 0.45) * clamp(0.75 + swell * 2.5, 0.2, 1.6);
	float mu_v = max(dot(n, v), 0.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - mu_v, 5.0);
	col += sunlight * glint * water * smoothstep(-0.02, 0.10, day) * shade * (1.0 - cloud);
	col += earth_air(day, 0.3) * fresnel * water * 0.2;

	// City lights on the night side, from Black Marble; under cloud they blur
	// and dim.
	float night = 1.0 - smoothstep(-0.10, 0.02, day);
	if (night > 0.0 && lw.x > 0.0) {
		float overcast = inline_clouds ? cloud : earth_cloud_crisp(g, TIME, max(cloud_octaves - 2, 2), fw);
		float city = pow(lw.x, 2.2) * (1.0 - sea);
		vec3 lamp = mix(vec3(1.0, 0.50, 0.18), vec3(1.0, 0.82, 0.58), smoothstep(0.4, 0.9, lw.x));
		col += lamp * city * night * (1.0 - overcast * 0.8) * 2.4;
	}

	if (inline_clouds) {
		vec3 cloud_col = vec3(0.80, 0.82, 0.85) * (skylight * 0.5 + sunlight * smoothstep(-0.10, 0.32, day));
		col = mix(col, cloud_col, cloud * 0.92);
	}

	// Air thickens towards the limb: blue by day, orange over the terminator.
	float haze = 1.0 - exp(-0.035 / (mu_v + 0.05));
	col = col * (1.0 - haze * 0.7) + earth_air(day, 0.0) * haze * 0.8;
	ALBEDO = col;
}
