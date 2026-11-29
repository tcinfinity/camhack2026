shader_type spatial;
// The Earth seen from the second stage (CB-002 §1.2): continents from EarthMap
// with coasts roughened by noise, oceans with a sun glint, cloud in latitude
// bands, a dawn terminator and haze towards the limb. Noise is sampled in object
// space (so no pinched poles). Unshaded: it carries its own sun so the look
// does not depend on the scene's lights.
render_mode unshaded, fog_disabled, shadows_disabled;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
// Equirectangular: r land, g desert, b ice.
uniform sampler2D world_map : repeat_enable, filter_linear;
uniform vec3 sun_dir = vec3(0.8, 0.12, -0.59);
uniform float radius = 2000.0;

varying vec3 object_pos;
varying vec3 world_normal;
varying vec3 to_camera;

void vertex() {
	object_pos = VERTEX;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	to_camera = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float tri(vec3 p, vec3 w) {
	return texture(noise, p.yz).r * w.x + texture(noise, p.zx).r * w.y + texture(noise, p.xy).r * w.z;
}

// The same, blurred by `soft` mip levels: cloud without the grain.
float soft_tri(vec3 p, vec3 w, float soft) {
	return texture(noise, p.yz, soft).r * w.x + texture(noise, p.zx, soft).r * w.y
			+ texture(noise, p.xy, soft).r * w.z;
}

void fragment() {
	vec3 w = pow(abs(normalize(object_pos)), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec3 p = object_pos / radius;
	vec3 n = normalize(world_normal);
	vec3 v = normalize(to_camera);
	vec3 sun = normalize(sun_dir);

	vec3 g = normalize(object_pos);
	vec2 uv = vec2(atan(g.x, g.z) / (2.0 * PI) + 0.5, 0.5 - asin(g.y) / PI);
	vec2 warp = vec2(tri(p * 6.0 + 0.31, w), tri(p * 6.0 + 0.77, w)) - 0.5;
	warp += 0.4 * (vec2(tri(p * 23.0, w), tri(p * 23.0 + 0.5, w)) - 0.5);
	vec3 geo = textureLod(world_map, uv + warp * vec2(0.012, 0.024), 0.0).rgb;
	float land = smoothstep(0.4, 0.6, geo.r);
	float relief = soft_tri(p * 5.0 + 0.7, w, 0.5);
	float patches = soft_tri(p * 5.0 + 0.2, w, 1.0);
	float latitude = abs(asin(g.y)) * 180.0 / PI + (relief - 0.5) * 14.0;
	vec3 ground = mix(vec3(0.030, 0.095, 0.028), vec3(0.14, 0.13, 0.055),
			smoothstep(0.34, 0.74, relief * 0.7 + patches * 0.3));
	ground = mix(ground, vec3(0.055, 0.10, 0.06), smoothstep(42.0, 56.0, latitude));   // taiga
	vec3 sand = mix(vec3(0.52, 0.33, 0.15), vec3(0.34, 0.18, 0.08), smoothstep(0.4, 0.7, patches));
	ground = mix(ground, sand, smoothstep(0.25, 0.75, geo.g));
	float ice = max(smoothstep(0.4, 0.6, geo.b) * land, smoothstep(68.0, 76.0, latitude));
	ground = mix(ground, vec3(0.72, 0.76, 0.80), ice);
	land = max(land, ice * smoothstep(74.0, 80.0, latitude));   // sea ice
	// Blue water, paler over the shelves along the coasts.
	vec3 ocean = mix(vec3(0.008, 0.050, 0.170), vec3(0.015, 0.14, 0.28), smoothstep(0.05, 0.45, geo.r));
	vec3 surface = mix(ocean, ground, land);

	// Cloud: streaks drawn out along the latitudes, thick on the equator and the
	// storm tracks, thin over the desert belts.
	vec2 eddy = vec2(tri(p * 2.4 + 0.11, w), tri(p * 2.4 + 0.63, w)) - 0.5;
	vec3 q = (p + vec3(eddy.x, eddy.y * 0.3, eddy.y) * 0.45) * vec3(1.0, 2.4, 1.0);
	float c = soft_tri(q * 0.75 + 0.57, w, 1.5) * 0.62 + soft_tri(q * 1.9 + 0.13, w, 1.0) * 0.28
			+ tri(p * 7.0, w) * 0.10;
	float belt = exp(-pow(latitude / 8.0, 2.0)) * 0.45 + exp(-pow((latitude - 52.0) / 15.0, 2.0))
			- exp(-pow((latitude - 25.0) / 10.0, 2.0)) * 0.8;
	float cloud = smoothstep(0.47, 0.74, c + belt * 0.13);

	float day = dot(n, sun);
	float lit = smoothstep(-0.08, 0.35, day);
	// Low sun: the light on the surface and cloud tops turns orange.
	vec3 sunlight = mix(vec3(1.25, 0.55, 0.28), vec3(1.15, 1.1, 1.02), smoothstep(0.02, 0.45, day));
	float glint = pow(max(dot(reflect(-sun, n), v), 0.0), 90.0) * (1.0 - land) * (1.0 - cloud);

	// Night is dark; only the twilight keeps some skylight.
	float skylight = mix(0.006, 0.12, smoothstep(-0.18, 0.04, day));
	vec3 col = surface * (skylight + sunlight * lit);
	col += sunlight * glint * 1.8 * lit;
	col = mix(col, vec3(0.80, 0.82, 0.86) * (skylight * 0.4 + sunlight * lit * 0.85), cloud * 0.92);
	// Towns on the night side.
	col += vec3(1.0, 0.68, 0.3) * land * (1.0 - smoothstep(-0.16, -0.04, day)) * (1.0 - cloud)
			* smoothstep(0.72, 0.8, tri(p * 97.0, w)) * 1.4;
	// Air thickens towards the limb.
	float grazing = 1.0 - max(dot(n, v), 0.0);
	col = mix(col, vec3(0.20, 0.45, 0.95) * (skylight * 0.5 + lit), pow(grazing, 3.0) * 0.85);
	ALBEDO = col;
}
