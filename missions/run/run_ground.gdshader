shader_type spatial;
// The Run's ground (RunRoad): vertex colours from RunTerrain, plus detail the
// grid is too coarse to carry, drawn per pixel in world space:
// - broad mottling and fine grain in the dirt,
// - scattered pebbles (more off the track, a band of gravel on its edge),
// - tyre tread in the wheel ruts near the camera,
// - wind ripples on the open ground and rough rock on steep faces,
// - a small normal perturbation so the low sun picks the surface out.
// Detail fades with distance and with pixel footprint, so the low-res camera
// tiers do not shimmer. UV.x = rut (0..1) * track share, UV.y = track share.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_strength = 0.55;
uniform float detail_far = 90.0;          // metres: fine detail gone by here
uniform float pebble_density = 2.6;       // cells per metre

varying vec3 w_pos;
varying vec3 w_nrm;
varying vec2 terrain;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92),
		lessThan(c, vec3(0.04045)));
}

vec2 hash22(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.xx + a.yz) * a.zy);
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	terrain = UV;
}

void fragment() {
	vec3 base = srgb_to_linear(COLOR.rgb);
	float dist = length(w_pos - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(detail_far * 0.35, detail_far, dist);
	vec2 p = w_pos.xz;
	float track = terrain.y;
	float off = 1.0 - track;
	float steep = 1.0 - smoothstep(0.55, 0.85, w_nrm.y);

	// Broad mottling (always), finer grain (near only).
	float big = texture(noise_tex, p * 0.021).r;
	float mid = texture(noise_tex, p * 0.13 + vec2(0.37, 0.11)).r;
	float fine = texture(noise_tex, p * 0.9 + vec2(0.71, 0.53)).r;
	float shade = mix(0.84, 1.12, big);
	shade *= mix(1.0, mix(0.9, 1.08, mid), 0.5 + 0.5 * near);
	shade *= mix(1.0, mix(0.9, 1.06, fine), near);

	// Pebbles: one candidate per cell, kept by a density that is higher off the
	// track and in the gravel band on its edge.
	vec2 q = p * pebble_density;
	vec2 cell = floor(q);
	vec2 h = hash22(cell);
	vec2 h2 = hash22(cell + 17.0);
	float edge_band = track * (1.0 - track) * 4.0;
	float keep = mix(0.06, 0.32, off) + 0.25 * edge_band;
	float radius = mix(0.1, 0.3, h2.x);
	vec2 lp = fract(q) - 0.5 - (h - 0.5) * 0.45;
	float pd = length(lp);
	float footprint = length(fwidth(q));
	float aa = clamp(1.5 - footprint * 2.5, 0.0, 1.0);   // gone when a cell is under ~a pixel
	float pebble = (1.0 - smoothstep(radius * 0.7, radius, pd)) * step(h2.y, keep) * aa * near;
	float pebble_tone = mix(0.55, 1.18, step(0.62, h.x));   // mostly dark basalt, some pale
	shade = mix(shade, shade * pebble_tone, pebble * (1.0 - steep));

	// Tyre tread in the wheel ruts: fine bars across the track, near only.
	float tread_bars = smoothstep(0.35, 0.5, abs(fract(w_pos.z * 3.2) - 0.5));
	float tread_aa = clamp(1.5 - fwidth(w_pos.z * 3.2) * 2.5, 0.0, 1.0);
	shade *= 1.0 - terrain.x * tread_bars * 0.09 * tread_aa * near;

	// Steep faces: rough rock with darker cracks.
	float crack = smoothstep(0.55, 0.75, texture(noise_tex, vec2(p.y * 0.05 + p.x * 0.05, w_pos.y * 0.6)).r);
	shade *= mix(1.0, 1.0 - 0.25 * crack, steep);

	ALBEDO = base * shade;
	ROUGHNESS = mix(0.97, 0.85, track * 0.5);
	SPECULAR = 0.25;

	// Normal detail in world space, then back to view space.
	vec2 nm = texture(normal_tex, p * 0.35).rg * 2.0 - 1.0;
	vec2 nm_fine = texture(normal_tex, p * 1.7 + vec2(0.3, 0.6)).rg * 2.0 - 1.0;
	// Wind ripples on the open ground, wavy across the wind.
	float ripple_phase = dot(p, vec2(0.45, 0.89)) * 4.2 + mid * 9.0;
	float ripple_aa = clamp(1.5 - fwidth(ripple_phase) * 0.6, 0.0, 1.0);
	vec2 ripple = vec2(0.45, 0.89) * cos(ripple_phase) * 0.35 * off * (1.0 - steep) * ripple_aa;
	vec2 pebble_n = (lp / max(pd, 0.001)) * pebble * 0.6;
	vec2 tilt = (nm * 0.6 + nm_fine * 0.4 * near + ripple * near + pebble_n) * normal_strength;
	tilt *= mix(0.55, 1.0, off) * mix(0.45, 1.0, near);
	vec3 n = normalize(w_nrm + vec3(tilt.x, 0.0, tilt.y) * (1.0 + steep));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
