shader_type spatial;
// A hazard's lava (LavaSheet): a viscous front advancing from a source, ragged
// cooling edges, then the whole sheet crusting to black where it lies.
// UV is metres: x along the flow from its source (puddles: from the middle),
// y across it from the middle.
render_mode unshaded, cull_disabled;

#include "res://art/volcanic/lava_crust.gdshaderinc"

uniform bool radial = false;
uniform vec2 half_size = vec2(2.0, 2.0);  // the footprint: radial half sizes, else y only
uniform float front_m = 0.0;        // how far the front (radial: the spread, 0..1) has got
uniform float heat = 1.0;           // 1 molten .. 0 cold black rock
uniform float speed = 0.9;

varying float inside;               // metres inside the ragged boundary

float boundary(vec2 uv) {
	float lobe = smoothstep(0.2, 0.85, lava_noise(uv * 0.9 + 2.7)) * 0.75 + lava_noise(uv * 3.1) * 0.25;
	if (radial) {
		vec2 size = half_size * front_m;
		float corner = min(0.9, min(size.x, size.y) * 0.7);
		vec2 q = abs(uv) - size + corner;
		float sdf = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner;
		return lobe * 0.4 - sdf;
	}
	// the front pushes out in toes that creep at their own pace
	float toes = lava_noise(vec2(uv.y * 1.3, TIME * 0.35));
	// (while it is still crossing, the toes run far ahead of one another)
	float loose = 1.0 - smoothstep(0.8, 1.0, front_m / max(half_size.x, 0.01));
	float ahead = front_m + toes * (0.2 + 1.4 * loose) - 0.9 * loose - 0.2 - uv.x;
	float side = half_size.y + lobe * 0.5 - abs(uv.y);
	return min(ahead, side);
}

void vertex() {
	inside = boundary(UV);
	// a thick, rounded lip
	VERTEX.y += smoothstep(-0.05, 0.4, inside) * (0.1 + 0.08 * lava_noise(UV * 1.7))
		* (radial ? 0.7 : 1.0 + 0.8 * (1.0 - smoothstep(0.3, 1.4, front_m - UV.x)));
}

void fragment() {
	float edge = boundary(UV);
	if (edge < 0.0) {
		discard;
	}
	float rim = 1.0 - smoothstep(0.0, 0.55, edge);
	vec2 vel = radial ? vec2(0.12, 0.08) : vec2(speed * (0.45 + 0.55 * smoothstep(0.0, 1.2, edge)), 0.0);
	float t = lava_flowing(UV, vel, TIME, max(max(rim * 0.85, 0.15), 1.0 - heat));
	if (detail >= 3) {
		t += lava_glints(UV, TIME) * 0.2 * smoothstep(0.5, 0.75, t) * heat;
	}
	// the margins chill first; the advancing nose keeps breaking its crust
	float nose = radial ? 0.0 : 1.0 - smoothstep(0.05, 0.5, front_m + 0.1 - UV.x);
	t *= 1.0 - rim * 0.4;
	t = max(t, nose * (0.55 + 0.4 * lava_noise(UV * 4.0 + vec2(0.0, TIME * 1.5))));
	// the source wells up white
	float well = radial ? 0.0 : 1.0 - smoothstep(0.0, 1.3, UV.x + abs(UV.y) * 0.25);
	t = mix(t, 0.92, well * 0.6);
	// a thin skin of glow at the very edge keeps the outline readable
	t = max(t, (1.0 - smoothstep(0.0, 0.09, edge)) * 0.62);
	// cold rock keeps its plates and folds, faintly
	ALBEDO = lava_colour(clamp(t, 0.0, 1.0) * pow(heat, 0.7)) + vec3(0.12, 0.085, 0.085) * t * (1.0 - heat);
}
