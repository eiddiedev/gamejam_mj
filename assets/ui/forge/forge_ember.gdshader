shader_type spatial;
render_mode cull_disabled, depth_draw_never, ambient_light_disabled, shadows_disabled, specular_disabled;

// This pass is applied only to the actual chisel cuts on the old stone flakes.
uniform float heat : hint_range(0.,1.) = 0.;
uniform float source_x = 0.;
varying vec3 die;
varying vec3 facet_normal;
void vertex() {
	die = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	facet_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec2 p = vec2(die.x-source_x,die.z);
	float mineral = .5+.5*sin(p.y*21.+p.x*16.+1.2*sin(12.*p.y));
	float travel = clamp(.48-.64*p.y+.11*p.x+.045*mineral,0.,1.);
	float front = .27+.73*smoothstep(travel*.36,travel*.36+.34,heat);
	float facet = .5+.5*dot(normalize(facet_normal),normalize(vec3(.74,.37,-.56)));
	float intensity = front*sqrt(heat);
	ALBEDO = vec3(0.);
	vec3 amber = vec3(.90,.29,.020);
	vec3 gold = vec3(3.90,2.24,.27);
	EMISSION = mix(amber,gold,heat)*(.58+.35*facet+.09*mineral);
	ALPHA = intensity;
}
