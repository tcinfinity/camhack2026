shader_type canvas_item;
// The scene-change wipe (fx/Transition): slanted strips brush in from the right
// to black (phase 0..1) and leave the same way (1..2). Around each strip's edge
// the picture underneath glitches as the camera feed does (ps1_post / GlitchFX):
// red/blue split and rows torn sideways.

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float phase = 0.0;
uniform float strips = 9.0;
uniform float slant = 0.42;          // how far a strip falls across the screen
uniform float stagger = 0.4;         // share of the time the last strip waits
uniform vec3 fringe : source_color = vec3(0.36, 0.86, 0.93);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float p = phase <= 1.0 ? phase : phase - 1.0;
	// The strip this pixel is in, counted down the slant.
	float across = (uv.y - (1.0 - uv.x) * slant + slant) * strips / (1.0 + slant);
	float strip = floor(across);
	float local = clamp((p - hash(vec2(strip, 3.0)) * stagger) / (1.0 - stagger), 0.0, 1.0);
	local = local * local * (3.0 - 2.0 * local);
	// Its brush edge travels right to left, ragged along thin bristles.
	float bristle = (hash(vec2(floor(fract(across) * 14.0), strip)) - 0.5) * 0.09;
	float edge = mix(1.2, -0.2, local) + bristle * step(0.001, p) * step(p, 0.999);
	float ahead = uv.x - edge;       // > 0 once the edge has passed
	bool black = phase <= 1.0 ? ahead > 0.0 : ahead <= 0.0;

	// The wash: strongest mid-wipe and close to an edge.
	float wash = clamp(sin(p * 3.14159), 0.0, 1.0);
	float near_edge = 1.0 - smoothstep(0.0, 0.3, abs(ahead));
	float frame = floor(TIME * 30.0);
	float row = floor(uv.y * 54.0);
	float torn = step(0.72, hash(vec2(row, frame)));
	float shift = (hash(vec2(row, frame + 7.0)) - 0.5) * 0.11 * torn * wash * (0.35 + near_edge);
	float split = (0.003 + 0.016 * near_edge) * wash;
	vec2 at = vec2(clamp(uv.x + shift, 0.0, 1.0), uv.y);
	vec3 c;
	c.r = texture(screen, at + vec2(split, 0.0)).r;
	c.g = texture(screen, at).g;
	c.b = texture(screen, at - vec2(split, 0.0)).b;
	c = mix(c, c * 0.6 + fringe * 0.25, near_edge * wash * torn);
	c *= 1.0 - 0.22 * wash * mod(floor(FRAGCOORD.y / 2.0), 2.0);
	if (black) {
		c = vec3(0.0);
	}
	// A thin lit line on the edge, and a few torn rows of it thrown ahead.
	float line = 1.0 - smoothstep(0.0, 0.006, abs(ahead));
	float spark = torn * step(abs(ahead), 0.09) * step(0.8, hash(vec2(floor(uv.x * 40.0), row + frame)));
	c = mix(c, fringe, clamp(line * 0.9 + spark * 0.55, 0.0, 1.0) * step(0.02, local) * step(local, 0.98));
	COLOR = vec4(c, 1.0);
}
