shader_type spatial;
// Flowing lava in a channel: rivers, streaks down a cone, crater pools. UV.x
// runs 0..1 across, UV.y is metres along it. Unshaded, HDR so glow blooms it.
render_mode unshaded, cull_disabled;

#include "res://art/volcanic/lava_crust.gdshaderinc"

uniform float speed = 1.1;          // metres per second along UV.y, mid-channel
uniform float width_m = 3.4;

void fragment() {
	float off = abs(UV.x - 0.5) * 2.0;
	vec2 p = vec2((UV.x - 0.5) * width_m, UV.y);
	// the banks drag: slower and crusted over
	float bank = smoothstep(0.45, 1.0, off + (lava_noise(p * 0.8) - 0.5) * 0.4);
	float t = lava_flowing(p.yx, vec2(speed * (1.0 - 0.55 * off * off), 0.0), TIME, bank * 0.8);
	t *= 1.0 - bank * 0.45;
	ALBEDO = lava_colour(t * (0.95 + 0.05 * sin(TIME * 2.3 + UV.y * 0.8)));
}
