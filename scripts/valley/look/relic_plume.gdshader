shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform bool vapor = false;
varying vec2 salt;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.73, 18.27))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),
		mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),f.x),f.y);
}

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	salt = floor(center.xz*0.7);
	mat4 facing = mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
	facing[0].xyz *= length(MODEL_MATRIX[0].xyz);
	facing[1].xyz *= length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
}

void fragment() {
	vec2 uv = UV;
	float h = 1.0-uv.y;
	float curl = grain(uv*vec2(4.,3.)+salt+vec2(0.,TIME*3.8))-.5;
	float detail = grain(uv*8.+salt+vec2(0.,TIME*5.))-.5;
	float x = abs(uv.x-.5+curl*(.08+.23*h));
	if (vapor) {
		float puff = length((uv-.5)*vec2(2.1,2.4)) + .57*curl + .19*detail;
		ALBEDO = COLOR.rgb;
		ALPHA = (1.-smoothstep(.42,1.0,puff)) * COLOR.a * .58;
	} else {
		float width = (1.-pow(h,1.7))*.39*(.86+.22*curl);
		float flame = width-x + curl*.11 + detail*.035;
		float rim = smoothstep(-.055,.06,flame) * smoothstep(0.,.16,h);
		float core = smoothstep(.035,.30,flame)*(1.-.65*h);
		vec3 orange = mix(vec3(.85,.103,.012),vec3(1.,.44,.036),.35+.5*curl);
		vec3 heat = mix(orange,vec3(1.,.84,.39),core);
		ALBEDO = heat;
		EMISSION = heat*(.6+core*1.2);
		ALPHA = rim * COLOR.a;
	}
}
