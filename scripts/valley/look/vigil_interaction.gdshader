shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 ink : source_color = vec4(1.0, 0.76, 0.29, 1.0);
uniform float line_pixels = 1.65;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 view_normal = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec2 direction = (PROJECTION_MATRIX * vec4(view_normal.xy, 0.0, 0.0)).xy;
	float projected_length = length(direction * VIEWPORT_SIZE);
	if (projected_length > 0.001) {
		clip.xy += direction * (2.0 * line_pixels / projected_length) * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	ALBEDO = ink.rgb;
	ALPHA = 0.92;
}
