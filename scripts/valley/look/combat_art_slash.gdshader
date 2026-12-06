shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

// Dynamic hand-crafted elemental blade wave & aurora helix ribbon shader.
// UV.x = 0..1 along sweep arc (0 = tail, 1 = leading scimitar tip)
// UV.y = 0..1 across width (0 = outer cutting edge, 1 = inner wake)
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float sweep_span : hint_range(0.2, 1.0) = 0.85;
uniform float flow_speed = 11.0;
uniform float jag_scale = 24.0;
uniform vec3 edge_color = vec3(2.20, 1.95, 1.30);   // HDR razor edge
uniform vec3 mid_color = vec3(1.65, 0.62, 0.08);    // Saturated elemental body
uniform vec3 wake_color = vec3(1.15, 0.08, 0.38);   // Contrasting secondary wake
uniform vec3 accent_color = vec3(0.08, 1.35, 1.75); // Electric / aurora filament
uniform vec3 ink_color = vec3(0.06, 0.015, 0.12);   // Dark ink contrast rim
uniform float opacity : hint_range(0.0, 1.5) = 1.0;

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
	float v = 0.0;
	v += 0.55 * vnoise(p);
	v += 0.30 * vnoise(p * 2.13 + vec2(3.7, 1.9));
	v += 0.15 * vnoise(p * 4.37 - vec2(1.4, 5.2));
	return v;
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float t = TIME * flow_speed;

	// Fast snap-in head carve + progressive tail erosion!
	float head = mix(0.22, 1.02, smoothstep(0.0, 0.28, progress));
	float tail = mix(0.0, 0.84, smoothstep(0.26, 0.98, progress)) * sweep_span;
	float span = max(0.08, head - tail);
	float local_x = clamp((x - tail) / span, 0.0, 1.0);

	// Diagonal scimitar-point slant at head so outer cutting edge leads and inner wake sweeps back!
	float head_slant = head - y * 0.16;
	float in_arc = smoothstep(tail - 0.02, tail + 0.10, x) * (1.0 - smoothstep(head_slant - 0.06, head_slant + 0.01, x));

	// Turbulent flame / wind noise flowing backward from the blade head
	vec2 flow_uv = vec2(x * jag_scale - t * 0.95, y * 5.2 + sin(x * 15.0 - t * 0.45) * 0.36);
	float n1 = fbm(flow_uv);
	float n2 = vnoise(vec2(x * jag_scale * 2.35 - t * 1.45, y * 11.5));

	// Curved crescent horn taper at BOTH tail (0.0) and leading katana point (1.0)!
	float tip_taper = 1.0 - pow(smoothstep(0.72, 1.0, local_x), 1.45) * 0.94;
	float tail_open = 0.32 + 0.68 * pow(local_x, 0.48);
	float width_rag = tail_open * tip_taper * (0.68 + 0.46 * n1);
	float cut_mask = 1.0 - smoothstep(max(0.015, width_rag - 0.13), width_rag + 0.07, y);

	// Razor-sharp leading cutting edge + dark ink contrast seam + dual energy filaments
	float outer_lip = (1.0 - smoothstep(0.0, (0.085 + 0.045 * n2) * tip_taper + 0.015, y)) * pow(local_x, 0.28);
	float ink_seam = smoothstep(0.06, 0.12, y) * (1.0 - smoothstep(0.13, 0.23, y)) * tip_taper;
	float wave_line = abs(y - (0.24 + 0.13 * sin(x * 19.0 - t * 1.15) + (n1 - 0.5) * 0.17) * tip_taper);
	float filament1 = (1.0 - smoothstep(0.009, 0.048, wave_line)) * smoothstep(0.10, 0.88, local_x);
	float wave_line2 = abs(y - (0.52 + 0.15 * cos(x * 24.0 - t * 1.55) + (n2 - 0.5) * 0.19) * tip_taper);
	float filament2 = (1.0 - smoothstep(0.008, 0.042, wave_line2)) * smoothstep(0.05, 0.78, local_x);

	// Tail erosion dissolve into flying fiery/stardust embers
	float dissolve_thresh = mix(0.58, -0.12, pow(local_x, 0.60)) + smoothstep(0.64, 1.0, progress) * 0.48;
	float survive = smoothstep(dissolve_thresh - 0.07, dissolve_thresh + 0.11, n1 * 0.72 + n2 * 0.38);

	// Rich saturated multi-color layering (ACES-friendly chromatic contrast!)
	vec3 col = mix(ink_color, wake_color, smoothstep(0.94, 0.36, y));
	col = mix(col, mid_color, smoothstep(0.64, 0.14, y) * (0.60 + 0.60 * n1));
	col = mix(col, ink_color, ink_seam * 0.62);
	col += accent_color * (filament1 * 1.35 + filament2 * 0.95);
	col = mix(col, edge_color, outer_lip * 0.92);
	float tip_flare = smoothstep(0.80, 0.99, local_x) * (1.0 - smoothstep(0.0, 0.22, y));
	col += edge_color * tip_flare * 0.75;

	float end_fade = 1.0 - smoothstep(0.84, 1.0, progress);
	float alpha = in_arc * cut_mask * survive * opacity * COLOR.a * end_fade;
	alpha = clamp(max(alpha, in_arc * outer_lip * survive * opacity * (1.0 - smoothstep(0.88, 1.0, progress))), 0.0, 1.0);
	if (alpha < 0.02) {
		discard;
	}
	ALBEDO = col;
	ALPHA = alpha;
}
