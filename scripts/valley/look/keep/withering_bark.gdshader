shader_type spatial;

uniform sampler2D bark_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D living_fissures : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float ridged_base = 0.;
uniform float weathered : hint_range(0.0,1.0) = 0.62;
uniform float damp_height = 2.7;
uniform float grain = 0.79;
varying vec3 local_pos;
varying vec3 facet;

void vertex() {
	local_pos=VERTEX;
	facet=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

void fragment() {
	vec3 sample_color=texture(bark_color,UV).rgb;
	// Broad vertical fissures around the foot and fork prevent atlas stretch at a branch crotch.
	float foot_grain=ridged_base*(1.-smoothstep(3.,9.,local_pos.y));
	vec2 stripe_uv=vec2(atan(local_pos.z+.27,local_pos.x-.03)/6.283185+.5,local_pos.y);
	stripe_uv*=vec2(8.0,.45);
	vec3 ridges=texture(living_fissures,stripe_uv).rgb;
	sample_color=mix(sample_color,ridges*1.28,foot_grain*.78);
	float lightness=dot(sample_color,vec3(.28,.56,.16));
	float patina=clamp(.78+lightness*2.,.75,1.);
	// Weathered hardwood turns silver-grey; original bark furrows and photographed UVs stay intact.
	vec3 timber=mix(sample_color,lightness*vec3(.95,1.03,1.04),weathered*patina);
	float pockets=smoothstep(.12,.72,(.53*facet.z-.27*facet.x+facet.y*.24+.28));
	float foot=(1.-smoothstep(.27,damp_height+sin(local_pos.x*1.7)*.30,local_pos.y))*pockets;
	timber=mix(timber,timber*vec3(.71,.92,.66),foot*.68);
	vec3 graphite = mix(vec3(.046,.036,.033),vec3(.19,.137,.084),smoothstep(.06,.48,lightness));
	ALBEDO=mix(graphite,timber*vec3(.91,.82,.70),.46);
	NORMAL_MAP=texture(bark_normal,UV).xyz;
	NORMAL_MAP_DEPTH=grain*.60;
	ROUGHNESS=.96;
	SPECULAR=.12;
}
