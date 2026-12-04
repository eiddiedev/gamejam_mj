shader_type spatial;
render_mode unshaded, cull_front, specular_disabled, fog_disabled, shadows_disabled;

#include "res://scripts/prototype/ink_common.gdshaderinc"

uniform vec4 ink_color : source_color = vec4(0.05, 0.06, 0.07, 1.0);
uniform float width = 0.035;
// 0 = push along normals (smooth meshes), 1 = grow a centred box on every axis
uniform int mode = 0;
uniform float block_jitter = 0.0;
uniform float ref_distance = 16.0;

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 base = VERTEX;
	if (block_jitter > 0.0) {
		base += ink_corner_jitter(VERTEX, origin, block_jitter) / sc;
	}
	vec3 wp = (MODEL_MATRIX * vec4(base, 1.0)).xyz;
	float boil = floor(TIME * 8.0);
	// Pressure varies per corner and re-rolls a few times a second: hand-drawn "boil".
	float w = width * (0.5 + 1.0 * ink_hash3(floor(wp * 5.0) + vec3(boil * 0.37)));
	w *= length(CAMERA_POSITION_WORLD - wp) / ref_distance;
	if (mode == 1) {
		VERTEX = base + sign(VERTEX) * w / sc;
	} else {
		VERTEX = base + NORMAL * w / sc;
	}
}

void fragment() {
	ALBEDO = ink_color.rgb;
}
