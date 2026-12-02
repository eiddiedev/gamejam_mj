shader_type canvas_item;
render_mode unshaded;

uniform sampler2D camp : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float focus_shift : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	// Match the defocus to the window size so the camp reads the same at 1x and Retina.
	float lod = max(0.0, log2(0.0045 / SCREEN_PIXEL_SIZE.y)) * focus_shift;
	vec3 terrain = textureLod(camp, SCREEN_UV, lod).rgb;
	float edge = smoothstep(0.3, 0.72, distance(SCREEN_UV, vec2(0.5)));
	COLOR = vec4(terrain * (1.0 - focus_shift * (0.17 + 0.16 * edge)), 1.0);
}
