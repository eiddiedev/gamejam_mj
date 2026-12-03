shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

// x runs from tip to tip and y runs from the cutting edge into the wake.
void fragment() {
	float x = UV.x;
	float y = UV.y;
	float age = COLOR.g;
	float taper = smoothstep(0.0, 0.18, sin(3.14159 * x));
	float grain = sin(x * 71.0 + sin(x * 37.0 - age * 8.0) * 2.7);
	float rag = 0.69 + 0.14 * grain + 0.1 * sin(x * 113.0 + age * 6.0);
	float edge = 1.0 - smoothstep(0.02, 0.17, y);
	float sheen = exp(-y * 7.0);
	float split = abs(y - (0.29 + 0.12 * sin(x * 8.0 - age * 4.0)));
	float filament = (1.0 - smoothstep(0.012, 0.047, split)) * smoothstep(-0.4, 0.7, sin(x * 19.0 - age * 5.0));
	float flecks = smoothstep(0.14, 0.9, grain) * smoothstep(0.38, 0.83, y);
	vec3 ink = mix(vec3(0.012, 0.015, 0.047), vec3(0.12, 0.075, 0.29), 1.0 - y);
	vec3 steel = ink + vec3(0.16, 0.42, 0.91) * sheen + vec3(0.30, 0.50, 0.82) * filament;
	ALBEDO = mix(steel, vec3(1.3, 1.48, 1.64), edge);
	ALPHA = taper * COLOR.a * (1.0 - smoothstep(rag - 0.035, rag + 0.08, y)) * (1.0 - 0.76 * flecks);
}
