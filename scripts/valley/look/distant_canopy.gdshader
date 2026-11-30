shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "res://scripts/valley/look/field/crown_wash.gdshaderinc"

uniform sampler2D canopy_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_atlas : filter_linear_mipmap, repeat_disable;
uniform float start_distance = 105.0;
varying mat3 object_normal_to_view;
varying vec2 atlas_uv;

void vertex() {
	// Each tile is an orthographic bake of the same close-range tree. Normals
	// are in tree-local space so the lit crown responds to the scene's actual sun.
	vec3 center = vec3(0.0, 9.6, 0.0);
	mat4 world_to_tree = inverse(MODEL_MATRIX);
	vec3 direction = normalize((world_to_tree * vec4(MAIN_CAM_INV_VIEW_MATRIX[3].xyz, 1.0)).xyz - center);
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		direction = normalize((world_to_tree * vec4(MAIN_CAM_INV_VIEW_MATRIX[2].xyz, 0.0)).xyz);
	}
	float azimuth = atan(direction.x, direction.z);
	float column = mod(floor(azimuth * (4.0 / PI) + 0.5), 8.0);
	float pitch = asin(clamp(direction.y, -1.0, 1.0));
	float row = clamp(floor(pitch / radians(29.5) + 0.5), 0.0, 3.0);
	row += INSTANCE_CUSTOM.a * 4.0;
	atlas_uv = (vec2(column, row) + clamp(UV,vec2(.004),vec2(.996))) * .125;

	vec3 right = vec3(cos(azimuth), 0.0, -sin(azimuth));
	vec3 up = cross(direction, right);
	VERTEX = center + 32.0 * ((UV.x - .5) * right + (.5 - UV.y) * up);
	// The original mid-distance meshes and this single landscape-wide batch
	// switch at the same cell center; tree placement never changes between them.
	if (distance(INSTANCE_CUSTOM.xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) < start_distance) {
		VERTEX = center;
	}
	object_normal_to_view = mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX;
}

void fragment() {
	vec4 tint = texture(canopy_atlas, atlas_uv);
	ALBEDO = crown_pigment(tint.rgb) * COLOR.rgb;
	ALPHA = tint.a;
	ALPHA_SCISSOR_THRESHOLD = .34;
	NORMAL = normalize(object_normal_to_view * (texture(normal_atlas, atlas_uv).rgb * 2.0 - 1.0));
	ROUGHNESS = .94;
	SPECULAR = .12;
}
