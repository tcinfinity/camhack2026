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
//
// `detail` follows the graphics quality (RunRoad.set_detail): 0 Low = broad
// mottling only, flat normals; 1 Medium = + grain, pebbles, coarse normals;
// 2 High = + the reference's sand (ochre grade, paler track, wind-combed
// ripples, calmer coarse bumps); 3 Ultra = + Martian dirt: small dark soil clods,
// pale fine dust drifted into the hollows and along the track edge, dried-mud
// crack polygons in patches of the open ground, and darker packed dirt in the
// wheel ruts.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_strength = 0.55;
uniform float detail_far = 90.0;          // metres: fine detail gone by here
uniform float pebble_density = 2.6;       // cells per metre
uniform int detail = 2;                   // 0 Low .. 3 Ultra, see above
uniform vec3 dust_colour : source_color = vec3(0.78, 0.55, 0.40);
uniform float clod_density = 7.0;         // Ultra soil clods, cells per metre
uniform float crack_density = 0.9;        // Ultra dried-mud polygons per metre
// Ultra grade (the reference image): smooth ochre sand instead of blotchy red,
// a paler dusty track between darker ruts, sand ripples you can see.
uniform vec3 sand : source_color = vec3(0.87, 0.63, 0.41);
uniform vec3 track_sand : source_color = vec3(0.88, 0.67, 0.50);
uniform float sand_grade = 0.85;          // share of the sand palette on Ultra
uniform float smooth_blotches = 0.75;     // flattens the dark/light ground patches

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

// Distance to the nearest Voronoi edge (F2 - F1) and the cell's own hash.
vec2 voronoi_edge(vec2 q) {
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 h = hash22(cell + o);
			float d = length(o + h - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = h.x;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec2(d2 - d1, id);
}

void fragment() {
	vec3 base = srgb_to_linear(COLOR.rgb);
	if (detail <= 0) {
		// Low: broad mottling only.
		float big0 = texture(noise_tex, w_pos.xz * 0.021).r;
		ALBEDO = base * mix(0.86, 1.1, big0);
		ROUGHNESS = 0.95;
		SPECULAR = 0.25;
	} else {
		float dist = length(w_pos - CAMERA_POSITION_WORLD);
		float near = 1.0 - smoothstep(detail_far * 0.35, detail_far, dist);
		vec2 p = w_pos.xz;
		float track = terrain.y;
		float off = 1.0 - track;
		float steep = 1.0 - smoothstep(0.55, 0.85, w_nrm.y);
		float hi = detail >= 2 ? 1.0 : 0.0;   // High and Ultra: the finest layers

		// Broad mottling (always), finer grain (near only).
		float big = texture(noise_tex, p * 0.021).r;
		float mid = texture(noise_tex, p * 0.13 + vec2(0.37, 0.11)).r;
		float fine = texture(noise_tex, p * 0.9 + vec2(0.71, 0.53)).r;
		float shade = detail >= 2 ? mix(0.93, 1.06, big) : mix(0.84, 1.12, big);
		shade *= mix(1.0, mix(0.9, 1.08, mid), 0.5 + 0.5 * near);
		shade *= mix(1.0, mix(0.9, 1.06, fine), near * hi);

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
		pebble *= detail >= 3 ? 0.55 : 1.0;   // Ultra: quieter sand, the clods add their own
		float pebble_tone = mix(0.55, 1.18, step(0.62, h.x));   // mostly dark basalt, some pale
		shade = mix(shade, shade * pebble_tone, pebble * (1.0 - steep));

		// Tyre tread in the wheel ruts: fine bars across the track, near only.
		float tread_bars = smoothstep(0.35, 0.5, abs(fract(w_pos.z * 3.2) - 0.5));
		float tread_aa = clamp(1.5 - fwidth(w_pos.z * 3.2) * 2.5, 0.0, 1.0);
		shade *= 1.0 - terrain.x * tread_bars * 0.09 * tread_aa * near * hi;

		// Steep faces: rough rock with darker cracks.
		float crack = smoothstep(0.55, 0.75, texture(noise_tex, vec2(p.y * 0.05 + p.x * 0.05, w_pos.y * 0.6)).r);
		shade *= mix(1.0, 1.0 - 0.25 * crack, steep);

		vec3 colour = base * shade;
		vec2 dirt_n = vec2(0.0);
		float flat_ground = 1.0 - steep;
		if (detail >= 2) {
			// High and Ultra: the reference's sand. Keep each patch's brightness
			// (softened), take the ochre for its hue; the track a paler dusty sand.
			float lum = dot(colour, vec3(0.2126, 0.7152, 0.0722));
			vec3 sand_lin = srgb_to_linear(sand);
			float sand_lum = dot(sand_lin, vec3(0.2126, 0.7152, 0.0722));
			float soft_lum = mix(lum, sand_lum * shade, smooth_blotches);
			vec3 graded = sand_lin * (soft_lum / sand_lum);
			colour = mix(colour, graded, sand_grade * flat_ground);
			vec3 track_lin = srgb_to_linear(track_sand) * mix(0.92, 1.05, mid);
			colour = mix(colour, track_lin, track * (1.0 - terrain.x * 1.6) * 0.55 * flat_ground);
			// Sand ripples you can see on the open ground (the normals add relief).
			float ripple_wave = dot(p, vec2(0.45, 0.89)) * 8.5 + mid * 2.5;
			float ripple_fade = clamp(1.5 - fwidth(ripple_wave) * 0.6, 0.0, 1.0);
			colour *= 1.0 + 0.05 * cos(ripple_wave) * off * flat_ground * ripple_fade * near;
		}
		if (detail >= 3) {
			// Ultra: Martian dirt.
			// Packed dirt in the wheel ruts: darker and a little smoother.
			colour *= 1.0 - 0.12 * terrain.x * near;
			// Fine pale dust drifted into the hollows and banked on the track edge.
			float hollow = smoothstep(0.45, 0.8, mid * 0.6 + big * 0.4);
			float drift = clamp(hollow * mix(0.35, 0.75, off) + edge_band * 0.35 * mid, 0.0, 1.0);
			drift *= flat_ground * (1.0 - terrain.x);
			colour = mix(colour, srgb_to_linear(dust_colour) * mix(0.9, 1.08, fine), drift * 0.25);
			// Dried-mud cracks: polygons in patches of the open ground.
			vec2 vor = voronoi_edge(p * crack_density + vec2(big * 0.6, mid * 0.6));
			float crack_aa = clamp(1.5 - length(fwidth(p * crack_density)) * 6.0, 0.0, 1.0);
			float mud_patch = smoothstep(0.52, 0.66, texture(noise_tex, p * 0.045 + vec2(0.13, 0.77)).r);
			float lines = 1.0 - smoothstep(0.015, 0.06, vor.x);
			float mud = lines * mud_patch * off * flat_ground * (1.0 - drift) * crack_aa * near;
			colour *= 1.0 - 0.28 * mud;
			// Soil clods: small dark lumps, thicker off the track.
			vec2 cq = p * clod_density + vec2(5.3, 1.7);
			vec2 ch = hash22(floor(cq));
			vec2 ch2 = hash22(floor(cq) + 41.0);
			vec2 clp = fract(cq) - 0.5 - (ch - 0.5) * 0.5;
			float cd = length(clp * vec2(1.0, mix(0.7, 1.3, ch2.x)));
			float clod_r = mix(0.08, 0.22, ch2.x);
			float clod_aa = clamp(1.5 - length(fwidth(cq)) * 2.5, 0.0, 1.0);
			float clod_keep = mix(0.06, 0.24, off) * (1.0 - drift * 0.7);
			float clod = (1.0 - smoothstep(clod_r * 0.6, clod_r, cd)) * step(ch2.y, clod_keep) * clod_aa * near;
			colour = mix(colour, colour * mix(0.5, 0.75, ch.y), clod * flat_ground);
			dirt_n = (clp / max(cd, 0.001)) * clod * 0.5 - vec2(lines) * mud_patch * off * 0.15 * near;
		}
		ALBEDO = colour;
		ROUGHNESS = mix(0.97, 0.85, track * 0.5);
		SPECULAR = 0.25;

		// Normal detail in world space, then back to view space.
		vec2 nm = texture(normal_tex, p * 0.35).rg * 2.0 - 1.0;
		vec2 nm_fine = texture(normal_tex, p * 1.7 + vec2(0.3, 0.6)).rg * 2.0 - 1.0;
		// Wind ripples on the open ground, wavy across the wind.
		// Ultra: finer, straighter ripples (the reference's wind-combed sand).
		float ripple_phase = detail >= 2 ? dot(p, vec2(0.45, 0.89)) * 8.5 + mid * 2.5
			: dot(p, vec2(0.45, 0.89)) * 4.2 + mid * 9.0;
		float ripple_aa = clamp(1.5 - fwidth(ripple_phase) * 0.6, 0.0, 1.0);
		vec2 ripple = vec2(0.45, 0.89) * cos(ripple_phase) * 0.35 * off * (1.0 - steep) * ripple_aa;
		vec2 pebble_n = (lp / max(pd, 0.001)) * pebble * 0.6;
		// Ultra: the coarse bumps calmer (the low sun turned them into blotches),
		// the ripples carry the relief instead, as smooth sand does.
		float coarse = detail >= 2 ? 0.22 : 0.6;
		float ripple_k = detail >= 2 ? 1.6 : 1.0;
		vec2 tilt = (nm * coarse + (nm_fine * 0.4 + ripple * ripple_k) * near * hi + pebble_n + dirt_n) * normal_strength;
		tilt *= mix(0.55, 1.0, off) * mix(0.45, 1.0, near);
		vec3 n = normalize(w_nrm + vec3(tilt.x, 0.0, tilt.y) * (1.0 + steep));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
}
