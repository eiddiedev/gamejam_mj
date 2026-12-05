shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 ink : source_color = vec4(1.0, 0.76, 0.29, 1.0);
uniform float line_pixels = 1.65;
// Watcher XZ in metres, night blend, mist strength. Shared by all marked props.
uniform vec4 field_lighting = vec4(0.0);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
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
	float distance_m = distance(world_xz, field_lighting.xy);
	float fade_end_m = mix(8.0, 5.0, clamp(field_lighting.w, 0.0, 1.0));
	float fade = clamp(field_lighting.z, 0.0, 1.0) * smoothstep(2.5, fade_end_m, distance_m);
	ALBEDO = ink.rgb;
	ALPHA = ink.a * mix(0.92, 0.07, fade);
}
