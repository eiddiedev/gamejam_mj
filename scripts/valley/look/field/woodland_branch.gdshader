shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform sampler2D bark_color : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic;
void fragment() {
	ALBEDO = texture(bark_color,UV).rgb;
	NORMAL_MAP = texture(bark_normal,UV).rgb;
	NORMAL_MAP_DEPTH = .53;
	ROUGHNESS = .94;
}
