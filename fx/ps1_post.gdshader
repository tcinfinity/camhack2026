shader_type canvas_item;
// Camera feed post-process (CB-001 tiers, set by FeedView.apply_tier): Bayer
// ordered dither then colour quantisation, film grain, faint scanlines, plus the
// glitch and loss-of-signal effects. Mk I is the original PS1 feed.

uniform vec2 feed_size = vec2(320.0, 180.0);
uniform float levels = 32.0;
// 1.0 spreads the dither over one quantisation step (invisible banding fix);
// 2.0 gives the visibly grainy checker of docs/design/04.
uniform float dither_strength = 2.0;
uniform float scanline_strength = 0.025;
// Film grain (Mk III). 0 = off.
uniform float grain = 0.0;
// Linear tiers sample at the UV (bilinear); pixel tiers at texel centres.
uniform bool smooth_sample = false;
// Loss of signal: 1 = greyscale frozen frame with static (set by FeedView).
uniform float lost = 0.0;
// Glitch (set by GlitchFX): rows in glitch_band (UV y range) shift by
// glitch_shift (UV x) with a red/blue split of glitch_split feed pixels, or
// with glitch_repeat = 1 repeat the rows just above the band.
uniform vec2 glitch_band = vec2(-1.0, -1.0);
uniform float glitch_shift = 0.0;
uniform float glitch_split = 0.0;
uniform float glitch_repeat = 0.0;

const float BAYER[16] = float[](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

void fragment() {
	vec2 uv = UV;
	float split = 0.0;
	if (uv.y >= glitch_band.x && uv.y < glitch_band.y) {
		if (glitch_repeat > 0.5) {
			float h = glitch_band.y - glitch_band.x;
			uv.y = glitch_band.x - h + mod(uv.y - glitch_band.x, h);
		} else {
			uv.x = fract(uv.x + glitch_shift);
			split = glitch_split;
		}
	}
	vec2 px = floor(uv * feed_size);
	vec2 at = smooth_sample ? uv : (px + 0.5) / feed_size;
	vec3 c = texture(TEXTURE, at).rgb;
	if (split > 0.0) {
		c.r = texture(TEXTURE, at + vec2(split, 0.0) / feed_size).r;
		c.b = texture(TEXTURE, at - vec2(split, 0.0) / feed_size).b;
	}
	px = floor(UV * feed_size);  // dither and scanlines stay on the screen grid
	int i = int(mod(px.x, 4.0)) + int(mod(px.y, 4.0)) * 4;
	float threshold = (BAYER[i] + 0.5) / 16.0 - 0.5;
	c += threshold * dither_strength / (levels - 1.0);
	c = floor(c * (levels - 1.0) + 0.5) / (levels - 1.0);
	c *= 1.0 - scanline_strength * mod(px.y, 2.0);
	if (grain > 0.0) {
		float g = fract(sin(dot(px + fract(TIME * 7.13) * 97.0, vec2(12.9898, 78.233))) * 43758.5453);
		c += (g - 0.5) * grain;
	}
	if (lost > 0.0) {
		float grey = dot(c, vec3(0.299, 0.587, 0.114)) * 0.72;
		float frame = floor(TIME * 24.0);
		float n = fract(sin(dot(px + vec2(frame * 17.0, frame * 31.0), vec2(12.9898, 78.233))) * 43758.5453);
		float band = smoothstep(0.06, 0.0, abs(fract(UV.y - TIME * 0.18) - 0.5));
		vec3 lost_c = vec3(grey + (n - 0.5) * 0.12 + band * 0.06);
		c = mix(c, lost_c, lost);
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
