shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D pigment : source_color, filter_linear_mipmap;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform vec4 charcoal : source_color = vec4(.235,.178,.155,1.);
uniform vec4 exposed_wood : source_color = vec4(.59,.45,.32,1.);
uniform vec4 cleft : source_color = vec4(.105,.115,.140,1.);
varying vec3 position_world;
varying vec3 surface_slope;

void vertex() {
	position_world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	surface_slope = normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

void fragment() {
	// Existing sculpt UVs make the few retained fissures follow each branch.
	vec3 weight = vec3(.26,.55,.19);
	vec3 oak = texture(pigment, UV).rgb;
	float detail = dot(oak, weight);
	float wash = dot(texture(pigment, UV, 1.65).rgb, weight);
	float groove = smoothstep(.14,.43,(wash-detail)/(.035+wash));
	vec3 paint = mix(charcoal.rgb, exposed_wood.rgb, smoothstep(.09,.52,wash)*.86);
	float ledge = smoothstep(.22,.72,surface_slope.y) * smoothstep(.20,.69,
			.40+.19*sin(position_world.y*2.2+position_world.x)+.24*cos(position_world.z*.75+position_world.y*.9));
	paint = mix(paint, vec3(.104,.143,.057),ledge*.73);
	paint = mix(paint, oak*vec3(.95,.76,.65), .25);
	ALBEDO = mix(paint, cleft.rgb, groove*.88);
	NORMAL_MAP = texture(relief, UV, .65).xyz;
	NORMAL_MAP_DEPTH = .48;
	ROUGHNESS = 1.;
}

void light() {
	float incidence = max(0., dot(NORMAL,LIGHT));
	float form = mix(incidence, smoothstep(.12,.82,incidence),.36);
	float edge = pow(1.-max(0.,dot(NORMAL, VIEW)), 2.6);
	float rim = LIGHT_IS_DIRECTIONAL ? 0. : edge*smoothstep(.05,.40,incidence)*.92;
	DIFFUSE_LIGHT += (form+rim)*LIGHT_COLOR*ATTENUATION/PI;
}
