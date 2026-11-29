// Mk I artefacts on a fake (CB-003 §6.2), whatever camera the player has:
// wobbling low-precision vertices, few colour levels with ordered dither, and
// torn scanlines. `strength` 0..1. Owner: WS-7.
shader_type spatial;
render_mode cull_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform float strength : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec2 grid = mix(vec2(800.0, 450.0), vec2(110.0, 62.0), strength);
	clip.xy = floor(clip.xy / clip.w * grid + 0.5) / grid * clip.w;
	POSITION = clip;
}

void fragment() {
	float line = floor(FRAGCOORD.y / 3.0);
	float tear = fract(sin(line * 12.9898 + floor(TIME * 9.0) * 78.233) * 43758.5453);
	if (tear < 0.16 * strength) {
		discard;
	}
	ivec2 cell = ivec2(FRAGCOORD.xy / 3.0) % 2;
	float dither = (float(cell.x * 2 + cell.y * 3 - cell.x * cell.y * 4) / 4.0 - 0.375) * strength;
	float levels = mix(32.0, 4.0, strength);
	vec3 colour = albedo.rgb * texture(albedo_texture, UV).rgb;
	ALBEDO = floor(colour * levels + 0.5 + dither) / levels;
	EMISSION = ALBEDO * 0.2 * strength;
	ROUGHNESS = 0.6;
}
