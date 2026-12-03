shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

// One camera-facing patch per real blade contact. All strokes use the same
// combat clock so pausing on a card also pauses the ink, chips and afterglow.
varying flat vec4 impression;

void vertex() {
	impression = INSTANCE_CUSTOM;
}

mat2 rotate_ink(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 v = b - a;
	return length(p - a - v * clamp(dot(p-a, v) / dot(v,v), 0.0, 1.0));
}

// Three cut-metal bind marks: a fork, a split lozenge, a hooked stave.
float letter(vec2 p, float shape) {
	float d = segment(p, vec2(-0.16,-0.92), vec2(0.09,0.92));
	if (shape < 0.34) {
		d = min(d, segment(p, vec2(-0.02,0.16), vec2(-0.68,0.65)));
		d = min(d, segment(p, vec2(-0.08,-0.33), vec2(0.66,0.22)));
		d = min(d, segment(p, vec2(0.66,0.22), vec2(0.57,0.61)));
	} else if (shape < 0.67) {
		d = min(d, segment(p, vec2(0.08,0.82), vec2(0.61,0.27)));
		d = min(d, segment(p, vec2(0.61,0.27), vec2(-0.05,-0.21)));
		d = min(d, segment(p, vec2(-0.05,-0.24), vec2(-0.50,0.14)));
	} else {
		d = min(d, segment(p, vec2(0.07,0.78), vec2(-0.55,0.34)));
		d = min(d, segment(p, vec2(-0.55,0.34), vec2(-0.47,-0.09)));
		d = min(d, segment(p, vec2(-0.08,-0.40), vec2(0.53,0.03)));
	}
	return d;
}

float band(float d, float width, float aa) {
	return 1.0 - smoothstep(width-aa, width+aa, d);
}

void fragment() {
	vec2 uv = (UV - vec2(0.5)) * vec2(2.0,-2.0);
	float age = impression.x;
	float seed = impression.y;
	float type = impression.z;
	float angle = impression.w * 6.2831853;
	float aa = max(fwidth(uv.x), fwidth(uv.y)) * 0.65;
	vec2 p = rotate_ink(-angle) * uv;
	float pursuit = step(0.35,type) * (1.0 - step(0.85,type));
	float burst = step(0.85,type);

	// The pressure stroke opens across the blade tangent, then gets eaten
	// from the heel. A dark bevel carries a thin silver-violet cutting edge.
	float opened = smoothstep(0.0,0.21,age);
	float tail = mix(-0.48,0.43,smoothstep(0.21,0.61,age));
	float span = max(0.002, mix(-0.30,0.78,opened) - tail);
	float t = clamp((p.x-tail)/span,0.0,1.0);
	float sweep = (-0.085 + 0.20*p.x*p.x + 0.10*p.x);
	float taper = sin(3.14159*t);
	float inside = smoothstep(tail,tail+0.04,p.x) * (1.0-smoothstep(tail+span-0.035,tail+span,p.x));
	float stroke = (0.027+0.044*opened) * taper;
	float slash = inside * band(abs(p.y-sweep),stroke,aa) * (1.0-smoothstep(0.32,0.65,age));
	float lip = inside * band(abs(p.y-sweep-stroke*0.64),stroke*0.26,aa) * (1.0-smoothstep(0.25,0.55,age));

	float rush = 1.0-pow(1.0-age,2.6);
	float size = mix(0.11,0.29+0.05*pursuit,smoothstep(0.0,0.23,age));
	vec2 drift = vec2(0.035+0.08*rush,0.025+0.12*rush);
	vec2 glyph = rotate_ink(0.19+0.48*(seed-0.5)) * (uv-drift);
	// Split halves shear apart at the end of the impression.
	glyph.x += sign(glyph.y)*smoothstep(0.52,0.95,age)*0.15;
	float main_d = letter(glyph/size,seed)*size;
	float reveal = smoothstep(0.012,0.14,age) * (1.0-smoothstep(0.43,0.90,age));
	float rune = reveal * band(main_d,0.020,aa);
	float coat = reveal * band(main_d,0.040,aa);
	float core = reveal * band(main_d,0.010,aa);
	float halo = reveal * exp(-main_d*39.0) * 0.60;
	if (burst > 0.5) {
		// The terminal spoke cuts two pieces off an elliptical seal.
		// The middle stays open around the enemy silhouette.
		vec2 oval = rotate_ink(-0.25 - 0.43*rush) * p * vec2(1.0,1.35);
		float radius = 0.13 + 0.52*rush;
		float rim = length(oval) - radius;
		float gate = smoothstep(0.14,0.64,abs(oval.x)/max(0.01,length(oval)));
		float torn = gate * smoothstep(0.02,0.11,age) * (1.0-smoothstep(0.23,0.64,age));
		coat = max(coat, torn*band(abs(rim),0.023*gate,aa));
		lip = max(lip,torn*band(abs(rim-0.012),0.009*gate,aa));
	}

	// Flakes clear the center and carry half-legible cuts out on the same sweep.
	for (int i=0; i<4; i++) {
		float n = float(i);
		if (i == 3 && burst < 0.5) { continue; }
		float a = -0.95 + n*1.36 + (seed-0.5)*0.45;
		vec2 axis = vec2(cos(a),sin(a));
		float travel = max(0.0,age-0.012*n);
		float k = 1.0-pow(1.0-travel,2.85);
		vec2 offset = axis*k*(0.46 + 0.105*n) + vec2(0.12*k,0.0);
		vec2 q = rotate_ink(-a + 0.29 + k*(n-1.5)*0.43)*(p-offset);
		float piece_size = (0.070+0.015*n) * (0.44+0.56*smoothstep(0.02,0.24,age));
		float distance_to_piece = letter(q/piece_size,fract(seed+0.39*n))*piece_size;
		float live = smoothstep(0.055,0.23,travel)*(1.0-smoothstep(0.44+0.065*n,0.80+0.047*n,travel));
		rune = max(rune,live*band(distance_to_piece,0.013,aa));
		coat = max(coat,live*band(distance_to_piece,0.026,aa));
		halo = max(halo,live*exp(-distance_to_piece*54.0)*0.31);
	}

	float flash = (1.0-smoothstep(0.008,0.20,age)) * (
		band(abs(p.y), 0.105*(1.0-smoothstep(0.0,0.49,abs(p.x))),aa) *
		(1.0-smoothstep(0.07,0.51,abs(p.x))) +
		band(abs(p.x), 0.045*(1.0-smoothstep(0.0,0.36,abs(p.y))),aa) *
		(1.0-smoothstep(0.0,0.37,abs(p.y))));
	vec3 bright = mix(vec3(0.51,0.075,1.30),vec3(1.30,0.58,1.65),core);
	vec3 hue = vec3(0.056,0.012,0.10);
	hue = mix(hue,vec3(0.39,0.045,0.81),halo);
	hue = mix(hue,bright,rune);
	hue = mix(hue,vec3(1.33,1.01,1.60),max(lip,min(1.0,flash)));
	float alpha = clamp(max(max(coat,halo*0.76),max(slash,max(lip,flash))),0.0,1.0);
	if (alpha < 0.012) { discard; }
	ALBEDO = hue;
	ALPHA = alpha;
}
