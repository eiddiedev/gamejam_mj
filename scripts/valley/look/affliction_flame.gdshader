shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform float watch_time;
uniform sampler2D solid_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying vec4 state;
varying vec3 box_point;
varying vec3 sight;
varying float view_advance;
varying flat int slices;

void vertex() {
	state=INSTANCE_CUSTOM;
	VERTEX.y+=.5;
	box_point=VERTEX;
	// Follow the viewing ray through a grounded volume. Orthographic and perspective
	// cameras both see the same three-dimensional footprint and vertical motion.
	vec3 view_pos=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 direction=PROJECTION_MATRIX[3][3]>.5 ? vec3(0.,0.,-1.) : normalize(view_pos);
	sight=inverse(mat3(MODELVIEW_MATRIX))*direction;
	view_advance=-direction.z/length(sight);
	float pixels=length(MODEL_MATRIX[0].xyz)*PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y*.5;
	if (PROJECTION_MATRIX[3][3]<.5) pixels/=max(.01,-view_pos.z);
	slices=pixels<25. ? 7 : (pixels<55. ? 10 : 16);
}

float hash(vec2 p) {
	vec3 a=fract(p.xyx*vec3(.1031,.11369,.13787));
	a+=dot(a,a.yzx+19.19);
	return fract((a.x+a.y)*a.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}

float tongue(vec2 xz,float y,vec2 base,float height,float width,float phase) {
	float h=y/height;
	vec2 curl=vec2(sin(7.3*h-phase),cos(5.6*h-phase*1.07))*(.122*h);
	float girth=width*pow(max(0.,1.-h),.63)*(.91+.15*sin(7.*h-phase));
	vec2 offset=xz-base-curl;
	offset.y=offset.y*1.61+offset.x*.45*sin(phase*.31+4.*h);
	return (1.-smoothstep(.008,girth+.009,length(offset)))*(1.-smoothstep(.77,1.,h));
}

void fragment() {
	vec3 ray=normalize(sight);
	vec3 safe_ray=mix(vec3(.00001),ray,greaterThan(abs(ray),vec3(.00001)));
	vec3 far_face=mix(vec3(-.5,0.,-.5),vec3(.5,1.,.5),greaterThanEqual(ray,vec3(0.)));
	vec3 travel=(far_face-box_point)/safe_ray;
	travel=mix(vec3(1000.),travel,greaterThan(abs(ray),vec3(.00001)));
	float span=max(0.,min(min(travel.x,travel.y),travel.z));
	float depth=textureLod(solid_depth,SCREEN_UV,0.).r;
	vec4 wall=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,mix(CLIP_SPACE_FAR,1.,depth),1.);
	span=min(span,max(0.,(VERTEX.z-wall.z/wall.w)/max(.0001,view_advance)));
	float phase=state.x;
	float t=watch_time*(3.25+.55*sin(phase*2.37))+phase*4.;
	mat2 rotation=mat2(vec2(cos(phase),sin(phase)),vec2(-sin(phase),cos(phase)));
	float tall=.80+.14*sin(t*.89), short_h=.48+.12*sin(t*1.23+2.5);
	float stride=span/float(slices);
	float opacity=0.;
	vec3 accumulated=vec3(0.);
	for (int i=0;i<16;i++) {
		if(i>=slices) break;
		vec3 q=box_point+ray*((float(i)+.5)*stride);
		float y=q.y;
		vec2 xz=rotation*(q.xz-(state.zw*.22+vec2(.08,.035))*y*y);
		float billow=noise2(xz*5.6+vec2(y*3.6+phase,y*6.-t));
		float ripple=noise2(xz.yx*10.2+vec2(phase+y*4.8,y*11.-t*1.56));
		xz+=vec2(billow-.5,ripple-.5)*(.06+.25*y);
		float h=y+(billow-.5)*.10;
		float fire=tongue(xz,h,vec2(-.045,.033),tall,.247,t);
		fire=max(fire,tongue(xz,h,vec2(.167,.054),short_h,.148,t*1.12+2.));
		fire=max(fire,tongue(xz,h,vec2(-.17,-.104),.43+.13*sin(t+3.),.139,t*.91+4.2));
		float density=smoothstep(.023,.76,fire)*(.73+.62*ripple);
		float smoke=(1.-smoothstep(.025,.184,length(xz-(billow-.5)*.18)))*
			smoothstep(.41,.68,y)*(1.-smoothstep(.72,.99,y))*smoothstep(.31,.70,ripple)*.15;
		float layer=1.-exp(-(density*18.+smoke)*stride);
		float heat=fire*.60+(1.-y)*.22+(ripple-.5)*.47;
		vec3 color=mix(vec3(.85,.035,.003),vec3(1.59,.29,.018),smoothstep(.28,.69,heat));
		color=mix(color,vec3(1.85,.89,.22),smoothstep(.64,.98,heat));
		color=mix(vec3(.073,.063,.062),color,smoothstep(.001,.036,density));
		accumulated+=(1.-opacity)*color*layer;
		opacity+=(1.-opacity)*layer;
	}
	float rate=.68+.17*sin(phase);
	float rise=fract(watch_time*rate+phase);
	vec3 ember=vec3(.17*sin(phase*6.+floor(watch_time*rate+phase)*3.)+.10*sin(rise*5.+phase),
		.38+.59*rise,.15*sin(phase*4.7+rise*2.));
	float nearest=clamp(dot(ember-box_point,ray),0.,span);
	float fleck=(1.-smoothstep(.004,.016,length(box_point+ray*nearest-ember)))*
		smoothstep(0.,.18,rise)*(1.-smoothstep(.66,1.,rise))*step(.001,span);
	ALBEDO=mix(accumulated/max(.0001,opacity),vec3(1.75,.57,.11),fleck);
	ALPHA=state.y*max(opacity,fleck);
}
