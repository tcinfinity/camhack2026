shader_type spatial;
// Flowing lava in a channel: rivers, streaks down a cone, crater pools, the
// cracks across the road. UV.x runs 0..1 across, UV.y is metres along it.
// Unshaded, HDR so glow blooms it. The middle runs fastest and hottest; surges
// of heat roll down it (Medium up) and glints run over the melt (Ultra).
render_mode unshaded, cull_disabled;

#include "res://art/volcanic/lava_crust.gdshaderinc"

uniform float speed = 1.1;          // metres per second along UV.y, mid-channel
uniform float width_m = 3.4;

void fragment() {
	float off = abs(UV.x - 0.5) * 2.0;
	vec2 p = vec2((UV.x - 0.5) * width_m, UV.y);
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
