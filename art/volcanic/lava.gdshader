shader_type spatial;
// Flowing lava in a channel: rivers, streaks down a cone, crater pools, the
// cracks across the road. UV.x runs 0..1 across, UV.y is metres along it.
// Unshaded, HDR so glow blooms it. The middle runs fastest and hottest; surges
// of heat roll down it (Medium up) and glints run over the melt (Ultra).
render_mode unshaded, cull_disabled;

#include "res://art/volcanic/lava_crust.gdshaderinc"

uniform float speed = 1.1;          // metres per second along UV.y, mid-channel
uniform float width_m = 3.4;
// The last fight's rivers: cooled crust with thin glowing cracks, creeping.
// Kept below the glow threshold, so only the hottest spots bloom at all.
uniform bool natural = false;

vec3 crusted(vec2 p) {
	p.y -= TIME * 0.22;     // the whole skin creeps: nothing stretches or pulses
	vec2 warp = vec2(lava_noise(p * 0.9), lava_noise(p * 0.9 + 7.3)) - 0.5;
	vec2 cell = lava_plates(p * vec2(0.75, 0.55) + warp * 1.3);
	float rough = lava_noise(p * 4.5 + warp * 2.0);
	// thin seams of uneven width, crusted shut in places
	float seam = (1.0 - smoothstep(0.015, 0.05 + 0.11 * lava_noise(p * 1.7), cell.x))
		* smoothstep(0.2, 0.5, lava_noise(p * 0.7 + 11.0));
	vec3 rock = vec3(0.016, 0.009, 0.008) * (0.5 + 1.6 * rough * (0.4 + cell.y));
	float warmth = (1.0 - smoothstep(0.0, 0.22, cell.x)) * seam;
	rock += vec3(0.07, 0.008, 0.0) * (1.0 - smoothstep(0.0, 0.2, cell.x));
	vec3 melt = mix(vec3(0.34, 0.035, 0.005), vec3(1.15, 0.32, 0.045), warmth * lava_noise(p * 2.6));
	return mix(rock, melt, seam);
}

void fragment() {
	float off = abs(UV.x - 0.5) * 2.0;
	vec2 p = vec2((UV.x - 0.5) * width_m, UV.y);
	if (natural) {
		ALBEDO = crusted(p);
	} else {
		// the banks drag: slower and crusted over
		float bank = smoothstep(0.5, 1.0, off + (lava_noise(p * 0.8) - 0.5) * 0.4);
		float t = lava_flowing(p.yx, vec2(speed * (1.0 - 0.55 * off * off), 0.0), TIME, bank * 0.75);
		t *= 1.0 - bank * 0.4;
		// the hot thread down the middle
		t += (1.0 - off * off) * 0.1 * (1.0 - bank);
		if (detail >= 1) {
			// surges of hotter melt rolling downstream
			float surge = smoothstep(0.55, 1.0, sin(UV.y * 0.31 - TIME * speed * 0.42 + lava_noise(p * 0.3) * 2.0));
			t += surge * 0.12 * (1.0 - bank) * smoothstep(0.35, 0.6, t);
		}
		if (detail >= 3) {
			t += lava_glints(p.yx, TIME) * 0.22 * smoothstep(0.5, 0.75, t);
		}
		ALBEDO = lava_colour(clamp(t, 0.0, 1.0) * (0.95 + 0.05 * sin(TIME * 2.3 + UV.y * 0.8)));
	}
}
