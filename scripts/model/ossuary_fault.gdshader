shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float progress : hint_range(0.0,1.0);
uniform bool released;
void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float a = atan(p.x,p.y); // Centerline points toward positive Y.
	float aa = max(.009,fwidth(r));
	float rim = 1.-smoothstep(.017,.017+aa,abs(r-.965));
	float border = 1.-smoothstep(.012,.012+aa,abs(abs(a)-1.42)*r);
	float spokes = abs(sin(a*15.5));
	float teeth = (1.-smoothstep(.13,.30,spokes))*smoothstep(.82,.90,r);
	float sweep = 1.-smoothstep(.022,.022+aa,abs(r-mix(.97,.30,progress)));
	float arc = max(rim,max(border,teeth));
	vec3 tint = vec3(.94,.055,.035);
	float hot = sweep*.80;
	float alpha = (.10+.14*progress) + .68*arc + .48*sweep;
	if (released) {
		float front = mix(.06,1.08,1.-pow(1.-progress,2.8));
		float lead = 1.-smoothstep(.04,.09+aa,abs(r-front));
		float ray = abs(fract(a*3.55 + sin(r*18.+a*3.)*.14 + r*.23)-.5);
		float cracks = (1.-smoothstep(.009,.040+aa*.15,ray*r))*(1.-smoothstep(front-.03,front+.07,r));
		// The blade strikes ahead of the body. Keep the short white core visible
		// on that side; leaving its center beneath the feet hides the contact.
		float blade_impact = length((p-vec2(0.,.53))/vec2(.72,.47));
		float punch = (1.-smoothstep(.08,.78,blade_impact))*(1.-smoothstep(.08,.31,progress));
		hot = lead*(1.-progress) + cracks*.6 + punch*1.32;
		alpha = (lead*.98+cracks*.95+arc*.25+.90*punch+.11*(1.-smoothstep(front-.15,front,r)))*(1.-smoothstep(.28,1.,progress));
	}
	ALBEDO = mix(tint,vec3(1.55,1.19,.98),clamp(hot,0.,1.));
	EMISSION = ALBEDO * (.45+hot*1.4);
	ALPHA = clamp(alpha,0.,.98);
}
