shader_type texture_blit;
render_mode blend_disabled;

uniform sampler2D source : hint_blit_source0, filter_nearest;
uniform bool downsample = false;

vec4 raw_texel(ivec2 coord) {
	vec4 value = texelFetch(source, coord, 0);
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// The opaque GL survey is RGB10_A2. Its original byte image takes the
	// high 8 bits. This conversion is the identity for RGBA8 mip sources.
	value.rgb = floor(round(value.rgb * 1023.0) * 0.25) / 255.0;
#endif
	return value;
}

void blit() {
	ivec2 extent = textureSize(source, 0);
	if (downsample) {
		ivec2 at = 2 * ivec2(UV * vec2(max(extent / 2, ivec2(1))));
		ivec2 right = ivec2(int(extent.x > 1), 0);
		ivec2 down = ivec2(0, int(extent.y > 1));
		vec4 sum = round(raw_texel(at) * 255.0)
			+ round(raw_texel(at + right) * 255.0)
			+ round(raw_texel(at + down) * 255.0)
			+ round(raw_texel(at + right + down) * 255.0);
		COLOR0 = floor((sum + 2.0) * 0.25) / 255.0;
	} else {
		COLOR0 = raw_texel(ivec2(UV * vec2(extent)));
	}
}
