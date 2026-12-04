shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://scripts/prototype/ink_common.gdshaderinc"

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.68, 1.0);
uniform vec4 mid : source_color = vec4(1.0, 0.66, 0.22, 1.0);
uniform vec4 outer : source_color = vec4(0.9, 0.32, 0.09, 1.0);
uniform vec4 ink_color : source_color = vec4(0.28, 0.07, 0.03, 1.0);
uniform float seed = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float boil = floor(TIME * 9.0);
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);
	float n = ink_noise(vec2(p.x * 5.0 + seed, p.y * 3.5 - boil * 0.9));
	float x = p.x + (n - 0.5) * 0.28 * p.y;
	float w = 0.42 * smoothstep(0.0, 0.22, p.y) * pow(max(1.0 - p.y, 0.0), 1.3);
	float shape = w - abs(x) + (n - 0.5) * 0.07;
	if (shape < 0.0) {
		discard;
	}
	vec3 c = outer.rgb;
	if (shape > 0.055) {
		c = mid.rgb;
	}
	if (shape > 0.12 && p.y < 0.55) {
		c = core.rgb;
	}
	if (shape < 0.022) {
		c = ink_color.rgb;
	}
	ALBEDO = c;
}
