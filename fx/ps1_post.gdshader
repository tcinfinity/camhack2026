shader_type canvas_item;
// PS1 feed post-process: 4x4 Bayer ordered dither, then 15-bit colour, faint scanlines.

uniform vec2 feed_size = vec2(320.0, 180.0);
uniform float levels = 32.0;
// 1.0 spreads the dither over one quantisation step (invisible banding fix);
// 2.0 gives the visibly grainy checker of docs/design/04.
uniform float dither_strength = 2.0;
uniform float scanline_strength = 0.025;

const float BAYER[16] = float[](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

void fragment() {
	vec2 px = floor(UV * feed_size);
	vec3 c = texture(TEXTURE, (px + 0.5) / feed_size).rgb;
	int i = int(mod(px.x, 4.0)) + int(mod(px.y, 4.0)) * 4;
	float threshold = (BAYER[i] + 0.5) / 16.0 - 0.5;
	c += threshold * dither_strength / (levels - 1.0);
	c = floor(c * (levels - 1.0) + 0.5) / (levels - 1.0);
	c *= 1.0 - scanline_strength * mod(px.y, 2.0);
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
