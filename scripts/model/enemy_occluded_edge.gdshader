shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_inverted, shadows_disabled;
stencil_mode read, compare_not_equal, 1;

// The body has already stamped its full silhouette into the stencil. Only the
// expanded outside edge survives, including when the entire enemy is behind a crown.
uniform sampler2D scenery_depth : hint_depth_texture, repeat_disable, filter_nearest;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec2 projected_normal = (MODELVIEW_NORMAL_MATRIX * NORMAL).xy;
	vec2 direction = projected_normal / max(length(projected_normal), 0.25);
	float width = clamp(VIEWPORT_SIZE.y / 460.0, 1.7, 3.4);
	vec2 axes = sign(vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]));
	clip.xy += axes * direction * (2.0 * width / VIEWPORT_SIZE) * clip.w;
	POSITION = clip;
}

void fragment() {
	float depth = textureLod(scenery_depth, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
#endif
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	// Reject a foot meeting the floor and the limbs crossing the same body.
	float gap = scene.z / scene.w - VERTEX.z;
	ALBEDO = vec3(1.6, 0.82, 0.34);
	ALPHA = smoothstep(0.22, 0.42, gap) * 0.92;
}
