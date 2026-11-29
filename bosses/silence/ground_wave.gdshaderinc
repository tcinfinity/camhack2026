// The Silence's shockwave as the ground itself (SilenceShockwave): up to two
// crests rolling down the road, with a trough either side and dying ripples
// behind. The shape here and in SilenceShockwave.height must stay the same, or
// the rover and the rocks would not sit on what is drawn.

uniform vec2 wave_d = vec2(0.0);     // metres along the road of each crest
uniform vec2 wave_amp = vec2(0.0);   // 0 (no wave) .. 1

const float WAVE_HEIGHT_M = 1.15;
const float WAVE_FULL_X = 6.5;       // full height to here from the road centre ...
const float WAVE_END_X = 11.5;       // ... and none from here (the lava rivers)

float wave_bell(float u, float at, float wide) {
	float k = (u - at) / wide;
	return exp(-k * k);
}

// Height (in crest heights) u metres beyond the crest, up the road from it.
float wave_profile(float u) {
	return wave_bell(u, 0.0, u < 0.0 ? 0.75 : 1.4)
		- 0.30 * wave_bell(u, -2.1, 0.9)
		- 0.45 * wave_bell(u, 3.2, 1.2)
		+ 0.34 * wave_bell(u, 6.2, 1.3)
		- 0.20 * wave_bell(u, 9.2, 1.4)
		+ 0.12 * wave_bell(u, 12.2, 1.5);
}

// Metres the ground stands above (or below) where it lay.
float wave_offset(float x, float d) {
	float taper = 1.0 - smoothstep(WAVE_FULL_X, WAVE_END_X, abs(x));
	if (taper <= 0.0) {
		return 0.0;
	}
	float ragged = 0.30 * sin(x * 1.7) + 0.16 * sin(x * 4.3 + 1.1);
	float rough = 1.0 + 0.18 * sin(x * 2.9 + 0.6) * sin(x * 1.13 + 2.0) + 0.09 * sin(x * 6.7);
	float h = 0.0;
	if (wave_amp.x > 0.0) {
		h += wave_amp.x * wave_profile(d - wave_d.x - ragged);
	}
	if (wave_amp.y > 0.0) {
		h += wave_amp.y * wave_profile(d - wave_d.y - ragged);
	}
	return h * WAVE_HEIGHT_M * taper * rough;
}
