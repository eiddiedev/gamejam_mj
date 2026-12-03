shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

varying flat vec4 mark;

void vertex() {
	mark = INSTANCE_CUSTOM;
	float span = length(MODEL_MATRIX[0].xyz);
	vec4 center = MODEL_MATRIX[3];
	center.xyz += INV_VIEW_MATRIX[2].xyz * .12;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * span,
		INV_VIEW_MATRIX[1] * span, INV_VIEW_MATRIX[2], center);
}

mat2 turn(float a) {
	float s = sin(a), c = cos(a);
	return mat2(vec2(c,s), vec2(-s,c));
}

float seam(float d, float width, float aa) {
	return 1. - smoothstep(width, width + aa, abs(d));
}

float stroke(vec2 p, vec2 a, vec2 b, float width, float aa) {
	vec2 v = b - a;
	vec2 offset = p - a;
	return seam(length(offset - v * clamp(dot(offset,v)/dot(v,v),0.,1.)), width, aa);
}

float kite(vec2 p, vec2 radius, float aa) {
	float d = dot(abs(p) / radius, vec2(1.)) - 1.;
	return 1. - smoothstep(0., aa / min(radius.x,radius.y), d);
}

vec3 ink(int species) {
	if (species == 0) { return vec3(.92,.57,.23); }
	if (species == 1) { return vec3(.31,.21,.95); }
	if (species == 2) { return vec3(1.,.19,.055); }
	if (species == 3) { return vec3(1.,.12,.06); }
	if (species == 4) { return vec3(.83,.065,.81); }
	if (species == 5) { return vec3(.88,.045,.31); }
	return vec3(1.,.64,.18);
}

float crest(vec2 p, int species, float t, float aa) {

	if (species == 0) {
		// Splintered bone. Three uneven fangs lean into the same fracture.
		p = turn(-.44)*p;
		return max(kite(p-vec2(-.21,-.03),vec2(.068,.36),aa),
			max(kite(p-vec2(-.01,.05),vec2(.08,.57),aa),kite(p-vec2(.21,.1),vec2(.052,.29),aa)));
	}
	if (species == 1) {
		p = turn(.46+t*.32)*p;
		vec2 q = vec2(abs(p.x),p.y*sign(p.x+.0001)) - vec2(.05,.04);
		float crescent = length(q/vec2(.39,.58));
		float hollow = length((q-vec2(-.085,.09))/vec2(.36,.53));
		return (1.-smoothstep(.97,1.02+aa,crescent))*smoothstep(.98,1.04+aa,hollow);
	}
	if (species == 2) {
		// The two torn wing pairs separate with ember scales on their torn edge.
		vec2 q = vec2(abs(p.x),p.y);
		float upper = kite(turn(.63)*(q-vec2(.27,.12)),vec2(.16,.46),aa);
		float lower = kite(turn(-.66)*(q-vec2(.23,-.19)),vec2(.15,.25),aa);
		float vein = stroke(q,vec2(.06,0.),vec2(.43,.37),.018,aa);
		return max(upper*(1.-vein*.82),lower);
	}
	if (species == 3) {
		p = turn(.17)*p;
		float spine = stroke(p,vec2(-.34,.32),vec2(-.08,.11),.036,aa);
		spine = max(spine,stroke(p,vec2(-.08,.11),vec2(-.18,-.06),.035,aa));
		spine = max(spine,stroke(p,vec2(-.18,-.06),vec2(.28,-.48),.034,aa));
		return max(spine, stroke(p,vec2(-.11,.04),vec2(.42,.28),.029,aa));
	}
	if (species == 4) {
		vec2 q = turn(.3+t*.8)*p;
		float facet = max(q.y,abs(q.x)*.866-q.y*.5);
		float triangle = seam(facet-.26,.026,aa);
		float inner = seam(max(-q.y,abs(q.x)*.866+q.y*.5)-.2,.019,aa);
		return max(triangle,inner);
	}
	if (species == 5) {
		float eclipse = seam(length(p+vec2(.04,0.))-.29,.035,aa);
		float crown = kite(vec2(abs(p.x)-.31,p.y-.13),vec2(.06,.29),aa);
		return max(max(eclipse,crown),kite(p-vec2(0.,.42),vec2(.075,.25),aa));
	}
	vec2 q = vec2(p.x,p.y*1.46);
	float sweep = smoothstep(-.30,.06,-q.y+.04);
	return max(seam(length(q)-.49,.025,aa)*sweep,
		max(seam(length(q)-.34,.03,aa)*sweep,kite(p-vec2(0.,.10),vec2(.07,.34),aa)));
}

void fragment() {
	int species = int(mark.x + .5);
	float t = clamp(mark.y,0.,1.);
	int phase = int(mark.z + .5); // wound, break, windup
	vec2 p = (UV-.5)*vec2(2.,-2.);
	float aa = max(.005, fwidth(p.x));
	float r = length(p);
	float size = phase == 2 ? mix(1.03,.64,t) : mix(.43,1.11,1.-pow(1.-t,3.));
	vec2 brush = p/size;
	// Slivers open outward during a kill, leaving a dark split where the body was.
	if (phase == 1) {
		float split = smoothstep(.045,.56,t) * .14;
		brush.x -= sign(p.x + p.y*.22) * split;
		brush.y += smoothstep(.30,1.,t)*.08*sin(brush.x*7.+mark.w*5.);
	}
	float glyph = crest(brush,species,t,aa/size);
	float rays = 0.;
	float leaf = 0.;
	float travel = phase == 2 ? 1.-t : t;
	// A coarse handful of individually shaped splinters; their tails give way
	// to blunt chips once the initial pressure front has passed.
	for (int i = 0; i < 7; i++) {
		float k = float(i);
		float spin = fract(sin(k*14.71+mark.w*18.73)*453.7);
		float a = k*.8976 + mark.w*6.28 + spin*.25;
		vec2 q = turn(a)*p;
		float dist = mix(.12,.58+.27*spin,1.-pow(1.-travel,2.));
		float lengthwise = (.06+.14*spin)*(1.-.50*travel);
		float chip = kite(q-vec2(dist,.04*t*t*(spin-.5)),vec2(lengthwise,.012+.022*spin),aa);
		rays = max(rays,chip);
		leaf = max(leaf,chip*spin);
	}
	float flare = (1.-smoothstep(.02,.3,t))*kite(p,vec2(.48,.087),aa);
	float core = max(flare, (1.-smoothstep(.02,.26,r)) * (1.-smoothstep(.04,.29,t)));
	float decay = (1.-smoothstep(.38,1.,t));
	if (phase == 2) {
		flare = 0.;
		core = 0.;
		decay = .34 + .64*smoothstep(.15,1.,t);
		rays *= .7;
	}
	float glow = exp(-r*r*(phase == 1 ? 11. : 21.)) * decay;
	vec3 tint = ink(species);
	vec3 luminous = mix(tint*1.37, vec3(1.65,1.3,1.16), clamp(core + glyph*.12 + leaf*.22,0.,1.));
	ALBEDO = luminous;
	EMISSION = luminous * (.30 + .70*max(glyph,core));
	ALPHA = clamp((max(max(glyph,rays),core) + glow*.16) * decay,0.,1.) * (1.-smoothstep(.88,1.,r));
}
