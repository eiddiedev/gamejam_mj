shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 edge_pixels = min(UV, vec2(1.0) - UV) / SCREEN_PIXEL_SIZE;
	float fade_pixels = 0.18 / max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y);
	vec2 inside = smoothstep(vec2(0.0), vec2(fade_pixels), edge_pixels);
	COLOR.a *= 1.0 - inside.x * inside.y;
}
