shader_type canvas_item;
render_mode unshaded;

// Per-texel arrival of ten, fifty and ninety percent of the original printed ink.
uniform sampler2D timing : repeat_disable, filter_linear;
uniform float card_frame;

void fragment() {
	vec3 t = texture(timing, UV).rgb * 23.;
	float first = 0.1 * smoothstep(t.r - 1., t.r, card_frame);
	float middle = 0.4 * smoothstep(t.r, max(t.r + 0.1,t.g), card_frame);
	float late = 0.4 * smoothstep(t.g, max(t.g + 0.1,t.b), card_frame);
	float finish = 0.1 * smoothstep(t.b, t.b + 1., card_frame);
	COLOR.a *= (first + middle + late + finish) * step(0.5,card_frame);
}
