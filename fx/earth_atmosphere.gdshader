shader_type spatial;
// The splash Earth's air: a shell around the planet, added over it. Each pixel
// marches its view ray through an exponential atmosphere (Rayleigh + Mie single
// scattering, with the planet's shadow and the sunlight reddened by its own path
// through the air), so the limb glows blue on the day side, orange at the
// terminator, brightest towards the sun, with a thin green airglow on the night
// side and a faint haze over the disc. Owner: A.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 sun_dir = vec3(0.92, 0.12, -0.38);
uniform float planet_radius = 1.0;  // in the shell's object units
uniform float air_radius = 1.03;    // the shell mesh's own radius
uniform int steps : hint_range(4, 32) = 16;  // the graphics quality sets it
uniform float intensity = 6.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float sq(float x) { return x * x; }

void fragment() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float rp = planet_radius * s;
	float ra = air_radius * s;
	vec3 ro = INV_VIEW_MATRIX[3].xyz;
	vec3 rd = normalize(world_pos - ro);
	vec3 oc = ro - c;
	float b = dot(oc, rd);
	float disc = b * b - (dot(oc, oc) - ra * ra);
	if (disc <= 0.0) {
		discard;
	}
	float sq_disc = sqrt(disc);
	float t0 = max(-b - sq_disc, 0.0);
	float t1 = -b + sq_disc;
	float dp = b * b - (dot(oc, oc) - rp * rp);
	if (dp > 0.0) {
		float tp = -b - sqrt(dp);
		if (tp > 0.0) {
			t1 = min(t1, tp);  // stops at the ground
		}
	}

	vec3 L = normalize(sun_dir);
	float thick = ra - rp;
	float hr = thick * 0.22;  // scale heights
	float hm = thick * 0.08;
	vec3 tau_r = vec3(0.045, 0.11, 0.27);  // vertical optical depths
	float tau_m = 0.02;
	vec3 beta_r = tau_r / hr;
	float beta_m = tau_m / hm;
	float ds = (t1 - t0) / float(steps);
	float od_r = 0.0;
	float od_m = 0.0;
	vec3 sum_r = vec3(0.0);
	vec3 sum_m = vec3(0.0);
	float airglow = 0.0;
	for (int i = 0; i < steps; i++) {
		vec3 pos = ro + rd * (t0 + (float(i) + 0.5) * ds);
		float r = length(pos - c);
		float hgt = max(r - rp, 0.0);
		float dr = exp(-hgt / hr) * ds;
		float dm = exp(-hgt / hm) * ds;
		od_r += dr * 0.5;
		od_m += dm * 0.5;
		float mu = dot((pos - c) / r, L);
		float horizon = -sqrt(max(2.0 * hgt / rp, 0.0));
		float sunlit = smoothstep(horizon - 0.04, horizon + 0.04, mu);
		float airmass = min(1.0 / max(mu + 0.12, 0.035), 40.0);
		vec3 sun_tau = (tau_r * exp(-hgt / hr) + tau_m * exp(-hgt / hm)) * airmass;
		vec3 view_tau = beta_r * od_r + beta_m * od_m;
		vec3 tr = exp(-(sun_tau + view_tau)) * sunlit;
		sum_r += tr * dr;
		sum_m += tr * dm;
		airglow += exp(-sq((hgt - thick * 0.35) / (thick * 0.06))) * ds * (1.0 - sunlit);
		od_r += dr * 0.5;
		od_m += dm * 0.5;
	}
	float cth = dot(rd, L);
	float ph_r = 3.0 / (16.0 * PI) * (1.0 + cth * cth);
	float g = 0.76;
	float ph_m = 3.0 / (8.0 * PI) * ((1.0 - g * g) * (1.0 + cth * cth))
			/ ((2.0 + g * g) * pow(max(1.0 + g * g - 2.0 * g * cth, 1e-4), 1.5));
	vec3 col = (sum_r * beta_r * ph_r + sum_m * beta_m * ph_m) * intensity;
	col += vec3(0.20, 0.55, 0.30) * airglow * 0.5;
	ALBEDO = col;
	ALPHA = 1.0;
}
