shader_type spatial;
// VolcanicHorizon's volcanoes: real cones lit by the scene's sun like the
// foreground rock, beyond the depth fog (so fog-free) and fading into the ash
// haze towards their foot. Dark basalt with ash-grey drifts, thin broken veins
// of dull lava down the upper flanks and a crusted crater glowing faintly.
// UV.x round the cone 0..1, UV.y 0 foot .. 1 rim, past 1 into the crater.
// energy / core / detail per graphics quality (LavaFX).
render_mode fog_disabled, cull_back;

uniform vec3 rock : source_color = vec3(0.1, 0.066, 0.063);
uniform vec3 haze : source_color = vec3(0.4, 0.13, 0.07);
uniform vec3 hot : source_color = vec3(1.0, 0.82, 0.34);
uniform vec3 warm : source_color = vec3(1.0, 0.33, 0.07);
uniform float energy = 2.9;
uniform float core = 1.0;
uniform int detail = 2;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + 1.7;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float up = UV.y;
	float flank = clamp(up, 0.0, 1.0);
	// streaks run down the slope: stretched round the cone, squashed up it
	vec2 q = vec2(UV.x * 220.0, up * 14.0);
	float grain = fbm(q * vec2(0.35, 1.0));
	float fine = noise(q * vec2(1.6, 5.0));
	vec3 ash = vec3(0.2, 0.17, 0.16);
	vec3 col = rock * (0.55 + 0.7 * grain + 0.25 * fine);
	col = mix(col, ash * (0.6 + 0.5 * fine), smoothstep(0.55, 0.8, grain) * 0.45 * (1.0 - flank * 0.4));
	// the haze takes the foot and leaves the summit standing clear
	float hz = mix(0.7, 0.22, smoothstep(-0.1, 0.85, up));
	ALBEDO = col * (1.0 - hz);
	ROUGHNESS = 0.93;
	SPECULAR = 0.25;
	float gain = energy / 2.9;
	vec3 glow = haze * hz;
	vec3 dull = vec3(warm.r, warm.g * 0.32, warm.b * 0.2);
	if (detail >= 1) {
		// thin veins down the upper flanks, each its own length, broken in places
		float x = UV.x * 90.0 + (fbm(vec2(up * 5.0, UV.x * 30.0)) - 0.5) * 1.4;
		float id = floor(x);
		float reach = mix(0.45, 0.9, hash(vec2(id, 3.0)));
		float vein = 1.0 - smoothstep(0.03, 0.09, abs(fract(x) - 0.5));
		vein *= step(0.55, hash(vec2(id, 9.0))) * smoothstep(reach - 0.04, reach + 0.08, flank);
		vein *= smoothstep(0.3, 0.6, noise(vec2(id * 3.1, up * 18.0)));
		glow += mix(dull * 0.5, warm * 0.75, flank * flank) * vein * (1.0 - hz) * 0.9 * gain * step(up, 1.0);
	}
	// the rim and the crater: dull red heat, a crusted floor with glowing seams
	float rim = smoothstep(0.9, 1.0, up) * (1.0 - smoothstep(1.0, 1.05, up));
	glow += dull * rim * (0.25 + 0.3 * fine) * gain;
	if (up > 1.0) {
		float seam = 1.0 - smoothstep(0.0, 0.12, abs(noise(q * 0.8) - 0.5));
		glow += mix(dull * 0.4, warm * 0.9, seam) * (0.6 + 0.4 * min(core, 1.0)) * gain;
		ALBEDO *= 0.3;
	}
	EMISSION = glow;
}
