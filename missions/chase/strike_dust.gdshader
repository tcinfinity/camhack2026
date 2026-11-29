// One billow of the strike's dust column: a camera-facing card with a ragged
// noisy edge, lit from above.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 colour : source_color = vec4(0.6, 0.35, 0.22, 1.0);
uniform float seed = 0.0;
uniform float glow = 0.0;   // fire inside the dust

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
			INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = noise(UV * 4.0 + seed) * 0.65 + noise(UV * 9.0 + seed * 1.7) * 0.35;
	float body = smoothstep(1.0, 0.35, length(p) + (n - 0.5) * 0.9)
			* smoothstep(1.0, 0.75, length(p));   // never the card's square edge
	float lit = 0.6 + 0.55 * (1.0 - UV.y) + (n - 0.5) * 0.5;
	vec3 fire = vec3(3.0, 1.3, 0.35) * glow * smoothstep(0.35, 0.75, n) * smoothstep(0.9, 0.1, length(p));
	ALBEDO = colour.rgb * lit + fire;
	// Thins as the camera comes up to it, so it never blanks the screen.
	ALPHA = body * colour.a * smoothstep(3.0, 11.0, -VERTEX.z);
}
