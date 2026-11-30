shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D mineral_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mineral_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 dry_stone : source_color = vec4(0.52,0.52,0.47,1.0);
uniform vec4 wet_stone : source_color = vec4(0.31,0.35,0.34,1.0);
uniform vec4 moss : source_color = vec4(0.31,0.36,0.22,1.0);
varying vec3 pos;
varying vec3 world_normal;
float hash(vec3 p) {
	p = fract(p * vec3(0.1031,0.1030,0.0973));
	p += dot(p,p.yxz+33.33);
	return fract((p.x+p.y)*p.z);
}
float stone_noise(vec3 p) {
	vec3 q=floor(p), t=fract(p);
	t=t*t*(3.-2.*t);
	return mix(mix(mix(hash(q),hash(q+vec3(1,0,0)),t.x),mix(hash(q+vec3(0,1,0)),hash(q+vec3(1,1,0)),t.x),t.y),mix(mix(hash(q+vec3(0,0,1)),hash(q+vec3(1,0,1)),t.x),mix(hash(q+vec3(0,1,1)),hash(q+vec3(1,1,1)),t.x),t.y),t.z);
}
void vertex() {
	pos=(MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	world_normal=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment() {
	float big=stone_noise(pos*.33+11.4);
	float grain=stone_noise(pos*5.0);
	float fleck=stone_noise(pos*19.0);
	float moss_amount=smoothstep(.42,.83,big*.62+grain*.30+fleck*.08+COLOR.g*.19)*(.36+.64*max(0.,world_normal.y));
	vec3 base=mix(wet_stone.rgb,dry_stone.rgb,COLOR.r*.55+grain*.18+big*.20);
	float snowline=smoothstep(83.,112.,-pos.z);
	base=mix(base,moss.rgb,moss_amount*.50*(1.-snowline));
	vec3 w=pow(abs(world_normal),vec3(5.));
	w/=max(.0001,w.x+w.y+w.z);
	vec3 f=pos*.75;
	vec3 albedo=texture(mineral_map,f.zy).rgb*w.x+texture(mineral_map,f.xz).rgb*w.y+texture(mineral_map,f.xy).rgb*w.z;
	float mineral=dot(albedo,vec3(.28,.55,.17));
	base*=mix(.58,1.10,smoothstep(.015,.62,mineral));
	float deposited=smoothstep(.62,.86,max(0.,world_normal.y)*.52+big*.36+grain*.14)*snowline;
	ALBEDO=mix(base*(.68+COLOR.r*.19+.09*grain+.07*fleck),vec3(.65,.70,.73)*(.90+.10*mineral),deposited*.89);
	vec2 nx=texture(mineral_normal,f.zy).rg*2.-1., ny=texture(mineral_normal,f.xz).rg*2.-1., nz=texture(mineral_normal,f.xy).rg*2.-1.;
	vec3 bump=vec3(0.,nx.y,nx.x)*w.x+vec3(ny.x,0.,ny.y)*w.y+vec3(nz.x,nz.y,0.)*w.z;
	bump-=world_normal*dot(bump,world_normal);
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*bump*.31);
	ROUGHNESS=.83+.13*grain;
	SPECULAR=.26;
}
