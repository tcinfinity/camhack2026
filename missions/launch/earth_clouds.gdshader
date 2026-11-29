shader_type spatial;
// The cloud deck of the launch Earth: a shell a little above the ground
// (EarthOrbitWorld turns it with the globe), so it slides over the land with
// parallax. Swirly domain-warped cover from earth_look's earth_cloud_crisp(), which
// earth_planet.gdshader also samples for the shadows on the ground. Lit by the
// same sun: white by day, gold and pink at dawn, staying lit a little past the
// ground's terminator, and grey under its own thicker parts on High and Ultra.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

#include "res://missions/launch/earth_look.gdshaderinc"

uniform vec3 sun_dir = vec3(0.8, 0.12, -0.59);
uniform float radius = 2003.0;
uniform int octaves = 7;
// Shade the cloud by its own thickness towards the sun (one more noise pass).
uniform bool self_shadow = true;

varying vec3 object_pos;

void vertex() {
	object_pos = VERTEX;
}

void fragment() {
	vec3 g = normalize(object_pos);
	mat3 turn = mat3(MODEL_MATRIX);
	vec3 n = normalize(turn * g);
	vec3 v = normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(object_pos, 1.0)).xyz);
	vec3 sun_o = normalize(transpose(turn) * normalize(sun_dir));
	float day = dot(g, sun_o);
	float fw = max(length(fwidth(object_pos)) / radius, 1e-6);
	float cover = earth_cloud_crisp(g, TIME, octaves, fw);

	// Denser cloud a step sunward means this part lies in its shade.
	float shade = 1.0;
	vec3 st = sun_o - g * day;
	float stl = length(st);
	if (self_shadow && cover > 0.01 && stl > 0.0001) {
		vec3 g2 = normalize(g + st / stl * 0.004);
		float ahead = earth_cloud_crisp(g2, TIME, max(octaves - 2, 2), fw);
		shade = clamp(1.0 - (ahead - cover) * 1.3, 0.55, 1.15);
	}

	float lit = smoothstep(-0.12, 0.30, day);
	vec3 sunlight = earth_sunlight(day + 0.04);
	vec3 col = vec3(0.84, 0.86, 0.89) * (sunlight * lit * shade + vec3(0.012, 0.016, 0.026));
	// Lumpy tops: up close the deck's surface catches the sun unevenly.
	col *= 0.86 + 0.55 * earth_fbm(g * 2400.0, 3, fw * 2400.0);
	// Thin cloud is greyer: the sea shows through it.
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.6, cover));

	// The same haze as on the ground, a little thinner (the deck is higher).
	float mu_v = max(dot(n, v), 0.0);
	float haze = 1.0 - exp(-0.05 / (mu_v + 0.06));
	col = col * (1.0 - haze * 0.6) + earth_air(day, 0.1) * haze * 0.6;
	ALBEDO = col;
	ALPHA = cover * 0.94;
}
