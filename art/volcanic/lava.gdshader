shader_type spatial;
// Flowing lava: dark crust plates drifting over a glowing melt. UV.x runs 0..1
// across a flow, UV.y is metres along it. Unshaded, HDR so glow blooms it.
render_mode unshaded, cull_disabled;

uniform vec3 hot : source_color;
uniform vec3 warm : source_color;
uniform vec3 crust : source_color;
uniform float speed = 1.1;          // metres per second along UV.y
uniform float width_m = 3.4;
uniform float crust_amount = 0.5;
uniform float energy = 2.4;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * width_m, UV.y - TIME * speed);
	float warp = noise(p * 0.7 + vec2(0.0, TIME * 0.15)) - 0.5;
	float n = noise(p * 1.1 + warp * 1.6) * 0.65 + noise(p * 2.9 - warp) * 0.35;
	// plates of crust, more of them along the banks
	float bank = smoothstep(0.55, 1.0, abs(UV.x - 0.5) * 2.0);
	float plate = smoothstep(0.62 - crust_amount * 0.2, 0.72, n + bank * 0.35);
	float pulse = 0.85 + 0.15 * sin(TIME * 2.3 + UV.y * 0.8);
	vec3 melt = mix(hot, warm, smoothstep(0.2, 0.62, n));
	ALBEDO = mix(melt * energy * pulse, crust, plate);
}
