shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D surveyed_color : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D surveyed_depth : hint_depth_texture, repeat_disable, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
}

void fragment() {
	vec2 at = SCREEN_UV;
	vec2 dx = vec2(1.5 / VIEWPORT_SIZE.x,0.);
	vec2 dy = vec2(0.,1.5 / VIEWPORT_SIZE.y);
	float center = textureLod(surveyed_depth,at,0.).r;
	float west = textureLod(surveyed_depth,at - dx,0.).r;
	float east = textureLod(surveyed_depth,at + dx,0.).r;
	float north = textureLod(surveyed_depth,at - dy,0.).r;
	float south = textureLod(surveyed_depth,at + dy,0.).r;
	float span = abs(1. / PROJECTION_MATRIX[2][2]);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	span *= 2.;
#endif
	vec3 wash = textureLod(surveyed_color,at,0.).rgb;
	float fold = max(2. * center - west - east, 2. * center - north - south) * span;
	float rake = ((east - west) + (south - north) * .6) * span;
	wash *= mix(.73,1.07,smoothstep(-1.1,1.1,rake));
	float nib = smoothstep(.43,1.95,fold);
	ALBEDO = mix(wash,vec3(.021,.037,.032),nib * .83);
	ALPHA = 1.;
}
