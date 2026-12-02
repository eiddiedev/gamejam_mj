shader_type canvas_item;
render_mode unshaded;
uniform sampler2D camp : hint_screen_texture, repeat_disable, filter_nearest;

void fragment() {
	vec3 scene = textureLod(camp, SCREEN_UV, 0.0).rgb;
	float value = dot(scene, vec3(0.2126, 0.7152, 0.0722));
	COLOR = vec4(vec3(max(0.0, value * 0.48 - 0.069)), COLOR.a);
}
