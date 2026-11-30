shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D original_pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;
uniform vec4 ivory : source_color = vec4(.66, .62, .51, 1.);
uniform float original_amount = 1.0;
uniform float snow = 0.;
uniform float old_chalk = 0.;
uniform bool shared_fossil = false;
uniform float burial_level = 0.;
instance uniform vec3 bone_echo = vec3(0.,0.,-3.);
uniform float fissure_side = 0.;
varying vec3 place;
varying vec3 local;
varying vec3 facing;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	local = VERTEX;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	float crack = local.x - .14 - local.y*.16 - sin(local.y*9.0+local.z*3.)*.07
				- sin(18.*local.z-local.y*11.)*.027;
	if (fissure_side != 0. && crack*fissure_side < .010) { discard; }
	vec2 uv_land = vec2(place.x*.13+place.y*.08, place.z*.13-place.y*.11);
	vec3 w = texture(weather, uv_land*.28).rgb;
	vec3 mineral = texture(weather, uv_land*1.81+vec2(.14,.62)).rgb;
	vec3 tex = texture(original_pigment, UV).rgb;
	float illuminated = dot(tex, vec3(.28,.57,.15));
	vec3 fossil = mix(ivory.rgb, mix(tex, vec3(illuminated)*vec3(1.04,.99,.88),.35), original_amount);
	if (shared_fossil) {
		// Use one weathered ivory palette across the separate scans. Read the
		// old photos only as local detail, keeping pits without their baked lighting.
		float wash = dot(texture(original_pigment,UV,3.7).rgb,vec3(.28,.57,.15));
		float pitting = clamp(log2((illuminated+.038)/(wash+.038)),-1.0,.7)*original_amount;
		float age = smoothstep(.25,.77,w.r*.64+mineral.g*.36);
		vec3 patina = mix(vec3(.50,.56,.55),vec3(.91,.87,.77),age);
		// The skull scan also carries dark interiors in its orbits.
		float cavities = (1.-smoothstep(.025,.115,wash))*original_amount;
		fossil = ivory.rgb*patina*(1.+pitting*.27)*(1.-.63*cavities);
	}
	fossil *= mix(.82,1.08,w.g);
	float upward = clamp(normalize(facing).y,0.,1.);
	float tide = 1. - smoothstep(-1.,1.65, place.y - burial_level);
	float damp = clamp(tide*.36 + (1.-upward)*.19,0.,.64);
	float lichen = smoothstep(.54,.70,.61*w.r + .39*mineral.b + upward*.12) * (1.-snow)*(1.-old_chalk)*.52;
	fossil = mix(fossil, mix(fossil*vec3(.56,.65,.42),vec3(.126,.155,.064),.39), lichen);
	fossil *= 1.-damp*.30;
	fossil = mix(fossil, fossil*vec3(1.19,1.10,.92),old_chalk*.5);
	fossil = mix(fossil,vec3(.63,.71,.74),snow*smoothstep(.49,.9,upward+(mineral.g-.5)*.26)*.72);
	if (!FRONT_FACING) { fossil *= .48; }
	ALBEDO = fossil * mix(.60,.75,snow);
	if (shared_fossil && bone_echo.z >= 0.) {
		float ring = 1.-smoothstep(.06,.88,abs(distance(place.xz,bone_echo.xy)-bone_echo.z));
		EMISSION = vec3(.90,.52,.19)*ring*(.28+.72*mineral.r);
	}
	ROUGHNESS = clamp(.80 + mineral.r*.16 - damp*.15, .62, .99);
	SPECULAR = .21;
}
