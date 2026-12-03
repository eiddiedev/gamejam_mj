shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never;

varying vec4 state;
varying vec3 local_pos;
void vertex() {
	state=INSTANCE_CUSTOM;
	local_pos=VERTEX;
}

void fragment() {
	vec3 normal=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	float rim=1.-abs(dot(normal,normalize(VIEW)));
	float edges=min(UV.x,min(UV.y,1.-UV.x-UV.y));
	float seam=1.-smoothstep(.008,.036+state.z*.023,edges);
	float growth=local_pos.y*.74+local_pos.x*.55+.10*sin(local_pos.z*12.+state.w);
	float cover=smoothstep(growth-.14,growth+.11,state.x*1.9-.85);
	vec3 tint=mix(vec3(.065,.22,.55),vec3(.21,.65,.99),clamp(.5+.42*normal.y+.31*normal.x,0.,1.));
	tint=mix(tint,vec3(.68,.92,1.),clamp(seam*.83+rim*.34,0.,1.));
	ALBEDO=tint;
	ALPHA=cover*state.y*(.31+.28*state.x+.23*rim+.25*seam);
}
