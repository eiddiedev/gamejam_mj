shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;

// One small orthographic view stores the same crop twice. The left tile is
// linear scene color and the right tile is reverse Z. The central crop of the
// 2:1 camera frustum has the same width and height in world metres.
uniform sampler2D plate_color : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D plate_depth : hint_depth_texture, repeat_disable, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	bool depth_tile = SCREEN_UV.x >= .5;
	vec2 source = vec2(SCREEN_UV.x + (depth_tile ? -.25 : .25), SCREEN_UV.y);
	if (depth_tile) {
		float z = textureLod(plate_depth, source, 0.).r;
		ALBEDO = vec3(z);
	} else {
		ALBEDO = textureLod(plate_color, source, 0.).rgb;
	}
}
