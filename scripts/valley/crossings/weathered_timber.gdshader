shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grain_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
void fragment() {
	vec2 board = vec2(UV.y * .29 + COLOR.r * 3.1, UV.x * .38 + COLOR.b * 2.3);
	vec3 wood = texture(grain_map,board).rgb;
	ALBEDO = mix(COLOR.rgb,wood,.74);
	float fissures = dot(wood,vec3(.28,.56,.16));
	ROUGHNESS = .77 + .15*(1.-fissures);
	SPECULAR=.24;
	// Surface-local differential basis keeps grain aligned with the long axis on each board.
	vec3 dp1=dFdx(VERTEX), dp2=dFdy(VERTEX);
	vec2 duv1=dFdx(board), duv2=dFdy(board);
	vec3 r2=cross(dp2,NORMAL), r1=cross(NORMAL,dp1);
	vec3 t=r2*duv1.x+r1*duv2.x, b=r2*duv1.y+r1*duv2.y;
	float scale=inversesqrt(max(max(dot(t,t),dot(b,b)),1e-7));
	vec2 grain=texture(grain_normal,board).rg*2.-1.;
	NORMAL=normalize(NORMAL+(t*grain.x+b*grain.y)*scale*.40);
}
