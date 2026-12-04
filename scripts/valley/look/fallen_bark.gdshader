shader_type spatial;
varying vec3 wood_pos;
varying float end_face;
uniform sampler2D bark : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

void vertex() {
	wood_pos = VERTEX;
	end_face = abs(NORMAL.y);
}

void fragment() {
	vec3 grain = texture(bark, vec2(UV.x * 1.9, wood_pos.y * .45)).rgb;
	if (end_face > .9) {
		vec2 core = wood_pos.xz - vec2(.035, -.019);
		float wear = texture(bark, wood_pos.xz * 1.7).r;
		float ring = length(core * vec2(1., 1.13)) * 24. + wear * .48;
		float latewood = smoothstep(.52, .95, sin(ring * TAU)) * (1. - smoothstep(.12, .5, fwidth(ring)));
		grain = mix(vec3(.26, .16, .082), vec3(.12, .071, .034), latewood) * (.73 + wear * 1.2);
	}
	ALBEDO = grain;
	ROUGHNESS = .94;
	SPECULAR = .18;
}
