shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
instance uniform float seed = 0.0;
instance uniform float heat = 1.0;
instance uniform float opacity = 1.0;

float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031,.11369,.13787));
	a += dot(a,a.yzx + 19.19);
	return fract((a.x+a.y)*a.z);
}
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}

void fragment() {
	vec2 at = UV*3.1+vec2(seed,seed*3.);
	float grains = noise(at*3.7)*.38+noise(at)*.62;
	float radius = length(UV) + .30*(grains-.5);
	float fuel = 1.-smoothstep(.65,.99,radius);
	float red = smoothstep(.23,.71,grains+radius*.12);
	float seams = 1.-smoothstep(.018,.085,abs(grains + .095*sin(TIME*3. + seed+at.x*1.6)-.57));
	vec3 burnt = mix(vec3(.055,.020,.015),vec3(.38,.045,.007),red*.83);
	burnt += vec3(.24,.041,.005)*seams*red;
	ALBEDO = mix(vec3(.040,.035,.042),burnt,heat);
	ALPHA = opacity*fuel*mix(.64,.76,heat)*(.73+.27*grains);
}
