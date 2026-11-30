shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
#include "res://scripts/valley/look/field/crown_wash.gdshaderinc"

uniform sampler2D leaf_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cut = .38;
varying vec3 leaf_normal;
varying float crown_wash;
void vertex() {
	vec3 p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	crown_wash = .50+.24*sin(dot(p,vec3(.69,.98,.37)))+.19*sin(dot(p,vec3(-.42,.28,1.17)));
	vec3 n = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	n.y = abs(n.y);
	leaf_normal = normalize(n+vec3(0.,.75,0.));
}
void fragment() {
	vec4 leaves = texture(leaf_map,UV);
	vec3 wash = mix(vec3(.76,.87,.92),vec3(1.23,1.14,.89),smoothstep(.28,.72,crown_wash));
	ALBEDO = crown_pigment(leaves.rgb)*COLOR.rgb*wash;
	ALPHA = leaves.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	NORMAL = normalize(mat3(VIEW_MATRIX)*leaf_normal);
	ROUGHNESS = .40;
	SPECULAR = .095;
}
