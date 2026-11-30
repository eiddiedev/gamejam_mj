shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D rock_color: source_color, repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D stone_grain: repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D moss: source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D snow: source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D field: repeat_enable,filter_linear_mipmap;
uniform int facies = 0;
varying vec3 p;
varying vec3 wall_normal;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wall_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
void fragment(){
	vec3 n=normalize(wall_normal);
	vec3 w=pow(abs(n),vec3(4.0));w/=max(.001,w.x+w.y+w.z);
	vec3 lichen=texture(field,p.xz*.042+p.y*.008).rgb;
	vec2 uv_a=vec2(p.z*.25,-p.y*.29),uv_b=p.xz*.26,uv_c=vec2(p.x*.28,-p.y*.27);
	vec3 a=texture(rock_color,uv_a).rgb*w.x+texture(rock_color,uv_b).rgb*w.y+texture(rock_color,uv_c).rgb*w.z;
	float lum=dot(a,vec3(.30,.51,.19));
	float top=smoothstep(.29,.94,n.y+(lichen.b-.5)*.50);
	if(facies==0){
		vec3 stone=mix(a,vec3(lum*.74,lum*.85,lum*.81),.54)*.72;
		ALBEDO=mix(stone,texture(moss,p.xz*.39).rgb*.90,top*smoothstep(.27,.70,lichen.r)*.88);
	}else if(facies==1){
		float bed=.90+.10*sin(p.y*4.2+(lichen.g-.5)*1.8);
		ALBEDO=vec3(lum*1.14,lum*.70,lum*.49)*bed;
	}else{
		vec3 bed=mix(a*.30,vec3(lum*.35,lum*.41,lum*.46),.65);
		ALBEDO=mix(bed,texture(snow,p.xz*.26).rgb*.91,smoothstep(.28,.86,n.y+(lichen.g-.5)*.48));
	}
	ROUGHNESS=.85;
	SPECULAR=.17;
	vec2 dd=texture(stone_grain,uv_a).rg*w.x+texture(stone_grain,uv_b).rg*w.y+texture(stone_grain,uv_c).rg*w.z-vec2(.5);
	vec3 tangent=normalize(vec3(1.,0.,0.)-n.x*n+vec3(.0001));
	vec3 bitangent=normalize(cross(tangent,n));
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(n+tangent*dd.x*.35+bitangent*dd.y*.35),0.)).xyz);
}
