shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform float intensity = 0.35;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = pow(clamp(1.0 - r, 0.0, 1.0), 2.4);
	ALBEDO = color.rgb * intensity;
	ALPHA = a;
}
