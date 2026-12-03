shader_type canvas_item;
render_mode unshaded;
float hash21(vec2 p) {
	vec3 a = fract(vec3(p.xyx)*.1031);
	a += dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float noise2(vec2 p) {
	vec2 f = fract(p);
	vec2 i = floor(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+1.),f.x),f.y);
}
void fragment(){
	float cloud = noise2(UV*vec2(8.,6.))*.55 + noise2(UV*vec2(37.,25.))*.25;
	float fibre = hash21(floor(FRAGCOORD.xy))*.18;
	float warmth = clamp(.70-.72*UV.y+.15*UV.x+cloud*.27+fibre,0.,1.);
	vec3 smoke = mix(vec3(.082,.064,.057),vec3(.285,.208,.139),warmth);
	COLOR = vec4(smoke, .31+.12*UV.y);
}
