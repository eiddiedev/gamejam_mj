shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;
uniform vec4 alloy : source_color;
uniform float iron = 0.;
uniform float metallic_amount = .68;
uniform float polished = .4;
varying vec3 p;
varying vec3 face;
void vertex() {
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	face=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec2 uv=vec2(p.x*.19+p.y*.14,p.z*.19+p.y*.075);
	vec3 var=texture(weather,uv*.31).rgb;
	float grain=texture(weather,uv*2.86).g;
	float tarnish=smoothstep(.37,.69,var.r*.65+grain*.24+var.b*.15);
	vec3 ox = mix(vec3(.065,.114,.086), vec3(.255,.094,.038),iron);
	vec3 base=alloy.rgb * mix(.77,1.23,grain);
	ALBEDO=mix(base,ox,tarnish*(.48+.42*iron));
	METALLIC=metallic_amount*(1.-tarnish*.76);
	ROUGHNESS=clamp(.58-polished*.14+tarnish*.37+.11*grain,.34,.98);
}
