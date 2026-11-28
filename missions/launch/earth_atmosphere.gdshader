shader_type spatial;
// The thin blue shell outside the limb: the far side of a slightly larger
// sphere, brightest next to the planet and fading to nothing at the outer edge.
// Worked out in world space, so it does not depend on how back faces flip.
render_mode unshaded, blend_add, cull_front, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 sun_dir = vec3(0.7, 0.25, -0.6);
// Share of the shell's radius that is air: sqrt(1 - (planet / shell)^2).
uniform float limb = 0.17;

varying vec3 world_pos;
varying vec3 centre;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	centre = MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec3 n = normalize(world_pos - centre);
	vec3 ray = normalize(world_pos - CAMERA_POSITION_WORLD);
	float depth = clamp(dot(n, ray) / limb, 0.0, 1.0);
	vec3 sun = normalize(sun_dir);
	float lit = smoothstep(-0.35, 0.4, dot(n, sun));
	// Forward scattering: the limb burns orange where the sun sits behind it.
	float toward_sun = pow(max(dot(ray, sun), 0.0), 8.0);
	vec3 col = mix(vec3(0.16, 0.42, 1.0), vec3(1.0, 0.5, 0.2), toward_sun);
	ALBEDO = col * (1.5 * lit + 2.2 * toward_sun + 0.04);
	ALPHA = depth * depth * 0.9;
}
