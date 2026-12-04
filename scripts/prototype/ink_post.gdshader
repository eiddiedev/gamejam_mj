shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;

#include "res://scripts/prototype/ink_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 ink_color : source_color = vec4(0.04, 0.055, 0.065, 1.0);
uniform vec4 haze_color : source_color = vec4(0.24, 0.34, 0.39, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.11, 0.18, 0.22, 1.0);
uniform vec4 light_tint : source_color = vec4(0.56, 0.68, 0.6, 1.0);
uniform float grade_amount = 0.48;
uniform float haze_near = 19.0;
uniform float haze_far = 36.0;
uniform float haze_max = 0.62;
uniform float edge_threshold = 0.038;
uniform float edge_strength = 0.88;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d * 2.0 - 1.0, 1.0);
	return -v.z / v.w;
}

void fragment() {
	float boil = floor(TIME * 7.0);
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	vec2 wob = (vec2(ink_noise(uv * vec2(85.0, 58.0) + boil * 2.7), ink_noise(uv * vec2(68.0, 92.0) - boil * 2.1)) - 0.5) * px * 2.0;
	vec2 suv = uv + wob;
	float d0 = lin_depth(suv, INV_PROJECTION_MATRIX);
	float w = 1.3;
	float dl = lin_depth(suv - vec2(px.x * w, 0.0), INV_PROJECTION_MATRIX);
	float dr = lin_depth(suv + vec2(px.x * w, 0.0), INV_PROJECTION_MATRIX);
	float du = lin_depth(suv - vec2(0.0, px.y * w), INV_PROJECTION_MATRIX);
	float dd = lin_depth(suv + vec2(0.0, px.y * w), INV_PROJECTION_MATRIX);
	float jump = max(max(dl - d0, dr - d0), max(du - d0, dd - d0)) / d0;
	float edge = smoothstep(edge_threshold, edge_threshold * 2.1, jump);
	edge *= 0.78 + 0.22 * ink_hash2(floor(FRAGCOORD.xy * 0.5) + boil);

	vec3 col = texture(screen_tex, uv).rgb;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	float warm = clamp((col.r - col.b) * 2.6 - 0.04, 0.0, 1.0);
	vec3 mapped = lum < 0.24
		? mix(ink_color.rgb, shadow_tint.rgb, lum / 0.24)
		: mix(shadow_tint.rgb, light_tint.rgb, clamp((lum - 0.24) / 0.52, 0.0, 1.0)) * (1.0 + max(lum - 0.76, 0.0));
	vec3 graded = mix(col, mapped, grade_amount);
	col = mix(graded, col, warm);

	col = mix(col, ink_color.rgb, edge * edge_strength * (1.0 - smoothstep(haze_near, haze_far, d0) * 0.45));
	float haze = smoothstep(haze_near, haze_far, d0) * haze_max;
	col = mix(col, haze_color.rgb, haze);

	float paper = 0.96 + 0.055 * ink_fbm(FRAGCOORD.xy * 0.011) + 0.025 * (ink_hash2(floor(FRAGCOORD.xy)) - 0.5);
	col *= paper;
	float vig = smoothstep(1.2, 0.38, length((uv - 0.5) * vec2(1.22, 1.0)) * 1.28);
	col *= mix(0.66, 1.0, vig);
	ALBEDO = col;
}
