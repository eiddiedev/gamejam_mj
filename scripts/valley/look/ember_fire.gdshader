shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec3 flame_outer = vec3(1.08, 0.17, 0.016);
uniform vec3 flame_mid = vec3(1.98, 0.59, 0.077);
uniform vec3 flame_core = vec3(3.25, 1.57, 0.48);
uniform vec3 spark_color = vec3(2.6, 0.71, 0.13);

varying float seed;

void vertex() {
	seed = MODEL_MATRIX[3].x*.39;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = normalize(mix(vec3(0.,1.,0.), INV_VIEW_MATRIX[1].xyz, .54+.46*smoothstep(.68,.98,abs(INV_VIEW_MATRIX[2].y))));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right,0.),vec4(up,0.),vec4(normalize(cross(right,up)),0.),MODEL_MATRIX[3]);
}

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.54);
}

float noise2(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1.)),f.x),f.y);
}

// Each tongue narrows and wanders as the air lifts it off the shared ember bed.
float lick(vec2 p, float base, float spread, float height, float phase, float shear) {
	float y = p.y/height;
	float wind = (sin(4.8*y-phase)+.47*sin(8.3*y+phase*1.25))*.095*y;
	float width = spread*pow(max(1.-y,0.),.67);
	float x = abs(p.x-base-wind-y*y*shear);
	return (1.-smoothstep(.04,1.,x/max(.014,width)))*(1.-smoothstep(.77,1.,y));
}

void fragment() {
	vec2 p=vec2(UV.x*2.-1., (1.-UV.y)*1.69);
	// Heat advects continuously from the coals into the tips.
	float t=TIME*2.6+seed;
	float n=noise2(vec2(p.x*4.+seed,p.y*6.-t*1.21));
	p.x += (n-.5)*(.045+.15*p.y);
	float center=lick(p,-.055,.40,.94+.12*sin(t),t,.15);
	float left=lick(p,-.30,.235,.64+.13*sin(t*1.38),t*.93,-.13);
	float right=lick(p,.245,.24,.71+.14*sin(t+.87),t*1.14,.10);
	float heat=max(center,max(left,right));
	float alpha = smoothstep(.04,.34,heat)*smoothstep(.0,.06,p.y);
	float value=heat*(1.-.60*p.y)+(n-.57)*.23;
	vec3 flame=mix(flame_outer,flame_mid,smoothstep(.20,.58,value));
	float heart=max(lick(p,-.075,.29,.68+.07*sin(t*1.24),t*.88,.05),
		lick(p,.145,.17,.42+.06*sin(t*.9),t*.72,-.04));
	flame=mix(flame,flame_core,smoothstep(.30,.74,heart));
	float sparks=0.;
	for (int i=0; i<9; i++) {
		float phase=float(i)*2.399+seed;
		float rise=fract(TIME*(.31+.018*float(i)) + phase);
		vec2 pos=vec2(sin(phase+rise*5.4)*(.23+.13*rise)+rise*.28,.67+rise*.98);
		vec2 d=(p-pos)/vec2(.016+.009*(1.-rise),.034+.016*(1.-rise));
		sparks=max(sparks,(1.-smoothstep(.24,1.,dot(d,d)))*smoothstep(.0,.21,rise)*(1.-smoothstep(.79,1.,rise)));
	}
	vec3 radiance=mix(flame,spark_color,step(alpha,sparks));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// Fit the HDR fire palette into the sRGB framebuffer without clipping the core.
	radiance=pow(radiance/(vec3(1.)+radiance),vec3(1./2.2));
#endif
	ALBEDO=radiance;
	ALPHA=max(alpha,sparks);
}
