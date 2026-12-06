shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

// Crisp non-circular cutout procedural multi-color ground VFX shader:
// mode 0 = Whirlwind razor cyclone sickles & dual-tone vortex filaments
// mode 1 = Leap Slam star-shatter volcanic fissures & crackling violet-cyan lightning veins (zero geometric circle!)
// mode 2 = Lantern Nova scalloped 12-petal celestial astrolabe & rich aurora chromatic waves
uniform int mode = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform vec3 col_core = vec3(2.05, 1.75, 1.10);
uniform vec3 col_primary = vec3(1.65, 0.52, 0.08);
uniform vec3 col_secondary = vec3(1.15, 0.12, 0.55);
uniform vec3 col_accent = vec3(0.10, 1.35, 1.75);
uniform vec3 col_ink = vec3(0.05, 0.015, 0.10);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	return 0.55 * vnoise(p) + 0.30 * vnoise(p * 2.17 + vec2(4.1, 2.3)) + 0.15 * vnoise(p * 4.41 - vec2(2.7, 1.5));
}

float ring_band(float r, float center, float half_w) {
	return 1.0 - smoothstep(half_w * 0.28, half_w, abs(r - center));
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x);
	float t = TIME;
	float ease = 1.0 - pow(1.0 - progress, 2.5);
	float fade = 1.0 - smoothstep(0.60, 1.0, progress);

	vec3 col = col_ink;
	float alpha = 0.0;

	if (mode == 0) {
		// Swirling wind-fire razor sickles (broken jagged outer sweep, never a plain circle)
		float swirl_a = a + r * 6.6 - t * 13.5;
		float n = fbm(vec2(swirl_a * 2.4, r * 7.0 - t * 5.2));
		float blade1 = pow(0.5 + 0.5 * sin(swirl_a * 3.0 + n * 2.6), 8.0) * smoothstep(0.18, 0.38, r) * (1.0 - smoothstep(0.78, 0.97, r));
		float blade2 = pow(0.5 + 0.5 * cos(swirl_a * 4.0 - n * 2.2 + 1.3), 9.5) * smoothstep(0.26, 0.52, r) * (1.0 - smoothstep(0.80, 0.98, r));
		float r_jag = r + sin(a * 5.0 - t * 12.0) * 0.045 + (n - 0.5) * 0.06;
		float shock = ring_band(r_jag, mix(0.42, 0.90, ease), 0.022) * smoothstep(0.15, 0.75, 0.5 + 0.5 * sin(a * 3.0 - t * 14.0));
		col = mix(col_ink, col_secondary, smoothstep(0.08, 0.45, blade1));
		col = mix(col, col_primary, smoothstep(0.35, 0.85, blade1));
		col += col_accent * blade2 * 1.45;
		col = mix(col, col_core, clamp(shock * 1.05 + blade1 * blade2 * 1.1, 0.0, 1.0));
		alpha = clamp(max(max(blade1 * 0.90, blade2 * 0.88), shock * 0.92) * fade, 0.0, 1.0);
	} else if (mode == 1) {
		// Jagged volcanic fissures + star-shatter blast wave + crackling violet-cyan lightning (NO circular border!)
		float n = fbm(p * 5.4 + vec2(0.0, -t * 1.5));
		float angular_warp = a + (n - 0.5) * 0.65;
		float rays = abs(sin(angular_warp * 5.0)) * abs(cos(angular_warp * 3.0 + 0.8));
		float crack_reach = mix(0.28, 0.96, ease) * (0.56 + 0.48 * vnoise(vec2(a * 5.5, 2.0)));
		float cracks = (1.0 - smoothstep(0.010, 0.072 * (1.0 - r * 0.48), rays)) * (1.0 - smoothstep(crack_reach - 0.12, crack_reach, r)) * smoothstep(0.04, 0.15, r);
		float r_star = r + abs(sin(a * 4.5 + 0.4)) * 0.08 + (n - 0.5) * 0.12;
		float crater = (1.0 - smoothstep(0.04, 0.28 * (1.0 - 0.30 * progress), r_star));
		// Jagged star-burst shockwave instead of compass circle!
		float r_blast = r + sin(a * 9.0 + n * 4.0) * 0.065 + (n - 0.5) * 0.09;
		float blast_wave = ring_band(r_blast, mix(0.22, 0.88, ease), 0.026) * smoothstep(0.25, 0.75, n + 0.22);
		// Forked lightning veins dancing outward
		float arc_line = abs(r - (mix(0.20, 0.84, ease) + sin(a * 11.0 + t * 22.0) * 0.065 + (n - 0.5) * 0.10));
		float lightning = (1.0 - smoothstep(0.005, 0.018, arc_line)) * (1.0 - smoothstep(0.45, 0.94, progress)) * step(0.38, vnoise(vec2(a * 8.0, t * 6.0)));

		float scorch = max(crater, cracks);
		col = mix(col_ink, col_secondary, smoothstep(0.12, 0.48, scorch));
		col = mix(col, col_primary, smoothstep(0.38, 0.82, scorch));
		col = mix(col, col_core, clamp(crater * 0.95 + cracks * 0.55 * n + blast_wave * 0.80, 0.0, 1.0));
		col += col_accent * lightning * 1.75;
		alpha = clamp(max(max(scorch * (1.0 - smoothstep(0.66, 1.0, progress)), blast_wave * fade), lightning), 0.0, 1.0);
		// Keep crisp cutout edges so no faint dark disc ever appears!
		alpha *= smoothstep(0.14, 0.36, alpha);
	} else {
		// Scalloped 12-petal celestial lotus-astrolabe + saturated emerald-cyan / gold / rose-violet dispersion!
		float rot1 = a + t * 1.5;
		float rot2 = a - t * 2.1;
		float scallop = 0.032 * cos(rot1 * 6.0);
		float wave_r = mix(0.18, 0.90, ease) + scallop;
		float r_cyan = ring_band(r, min(0.98, wave_r + 0.028), 0.014);
		float r_gold = ring_band(r, wave_r, 0.015);
		float r_rose = ring_band(r, max(0.02, wave_r - 0.028), 0.014);

		float r_outer = (0.68 * ease + 0.11) + 0.022 * sin(rot2 * 8.0);
		float r_inner = 0.42 * ease + 0.08;
		float outer_ast = ring_band(r, r_outer, 0.011);
		float inner_ast = ring_band(r, r_inner, 0.010);
		float ticks = (1.0 - smoothstep(0.018, 0.062, abs(sin(rot1 * 6.0)))) * step(r_inner, r) * step(r, r_outer);
		float star_curve = abs(r - (0.34 + 0.16 * cos(rot2 * 4.0)) * (0.32 + 0.74 * ease));
		float star_lace = 1.0 - smoothstep(0.005, 0.017, star_curve);
		float sun_rays = (1.0 - smoothstep(0.0, 0.22, r)) * pow(0.5 + 0.5 * cos(rot1 * 8.0), 5.0);

		vec3 aurora = mix(col_accent, col_secondary, 0.5 + 0.5 * sin(a * 2.0 + t * 3.5));
		aurora = mix(aurora, col_primary, 0.5 + 0.5 * cos(a * 3.0 - t * 2.6));

		col = col_ink;
		col += aurora * (star_lace * 1.25 + inner_ast * 1.05);
		col += col_primary * (outer_ast * 1.20 + ticks * 0.95);
		col += col_accent * r_cyan * 1.35 + col_core * r_gold * 1.15 + col_secondary * r_rose * 1.35;
		col = mix(col, col_core, clamp(sun_rays * 1.05, 0.0, 1.0));

		float pat = max(max(outer_ast, inner_ast), max(ticks * 0.85, max(star_lace, sun_rays)));
		float chr = max(r_cyan, max(r_gold, r_rose));
		alpha = clamp(max(pat * 0.88, chr * 0.94) * fade, 0.0, 1.0);
	}

	if (alpha < 0.05) {
		discard;
	}
	ALBEDO = col;
	ALPHA = alpha;
}
