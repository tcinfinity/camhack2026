shader_type spatial;
// The air outside the limb: the far side of a slightly larger sphere, shaded
// by the ray from the camera. Where the ray passes lowest over the ground it
// crosses the most air (density falls off exponentially with height), so the
// limb is a thin bright band that fades up into black, as in photographs from
// orbit: pale blue at the bottom and deep blue above on the day side, red and
// orange low over the terminator, a glare towards the sun when it sits behind
// the limb, and only a faint green airglow on the night side. The same air
// colour (earth_look's earth_air) hazes the ground and the cloud, so the limb
// and the band meet. Worked out in world space, so it does not depend on how
// back faces flip.
render_mode unshaded, blend_add, cull_front, depth_draw_never, fog_disabled, shadows_disabled;

#include "res://missions/launch/earth_look.gdshaderinc"

uniform vec3 sun_dir = vec3(0.7, 0.25, -0.6);
uniform float planet_radius = 2000.0;
uniform float air_radius = 2034.0;
// Scale height as a share of the air's thickness, and how thick it is.
uniform float scale_height = 0.16;
uniform float density = 2.2;

varying vec3 world_pos;
varying vec3 centre;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	centre = MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(world_pos - eye);
	vec3 sun = normalize(sun_dir);
	// The ray's lowest point (or the camera, if that is behind it).
	float t = max(dot(centre - eye, ray), 0.0);
	vec3 low = eye + ray * t;
	vec3 up = normalize(low - centre);
	float thick = air_radius - planet_radius;
	float h = clamp((length(low - centre) - planet_radius) / thick, 0.0, 1.0);
	// Air along the ray: thickest at the ground, nothing at the shell's edge.
	float rho = exp(-h / scale_height) * (1.0 - smoothstep(0.75, 1.0, h));
	float amount = 1.0 - exp(-density * rho);

	float mu = dot(up, sun);
	vec3 col = earth_air(mu, h);
	// Forward scattering: the limb burns where the sun is just behind it.
	float toward = max(dot(ray, sun), 0.0);
	float glare = pow(toward, 10.0) * 1.6 + pow(toward, 120.0) * 3.0;
	col += earth_sunlight(mu + 0.1) * glare * smoothstep(-0.25, 0.05, mu) * (0.3 + 0.7 * (1.0 - h));
	// Airglow: a thin, faint green line high over the night side.
	col += vec3(0.02, 0.07, 0.035) * earth_bell((h - 0.4) / 0.07) * (1.0 - smoothstep(-0.25, 0.05, mu));
	ALBEDO = col * 1.4;
	ALPHA = amount;
}
