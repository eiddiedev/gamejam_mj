// Red stores signed metres from the verge in [-4,+6]. Green is intermittent
// wheel / foot wear. Blue describes rock exposure along the surveyed trail.
uniform sampler2D trail_survey : hint_default_white, repeat_disable, filter_linear_mipmap;
uniform sampler2D trail_gravel : repeat_enable, filter_linear_mipmap_anisotropic;
// Pigments are authored in sRGB. Embedded Godot stage materials remember
// uniform defaults at bake time; fixed palette constants keep old and new
// stage instances on the same authored colors after a shader-only edit.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
const vec3 LOAM = vec3(0.3400, 0.2620, 0.2050);
const vec3 DUST = vec3(0.7450, 0.6320, 0.4610);
const vec3 WET_PEAT = vec3(0.2390, 0.2780, 0.2600);
const vec3 RIVER_SHINGLE = vec3(0.5940, 0.6220, 0.5840);
const vec3 SAND_CUT = vec3(0.4780, 0.3390, 0.2570);
const vec3 SAND_GRIT = vec3(0.8000, 0.6740, 0.4800);
const vec3 SNOW_SLATE = vec3(0.2700, 0.3600, 0.4050);
const vec3 SNOW_ICE = vec3(0.6800, 0.7400, 0.7400);
#else
const vec3 LOAM = vec3(0.0946, 0.0558, 0.0347);
const vec3 DUST = vec3(0.5148, 0.3572, 0.1797);
const vec3 WET_PEAT = vec3(0.0466, 0.0628, 0.0550);
const vec3 RIVER_SHINGLE = vec3(0.3116, 0.3448, 0.3002);
const vec3 SAND_CUT = vec3(0.1942, 0.0941, 0.0537);
const vec3 SAND_GRIT = vec3(0.6038, 0.4119, 0.1960);
const vec3 SNOW_SLATE = vec3(0.0593, 0.1065, 0.1364);
const vec3 SNOW_ICE = vec3(0.4200, 0.5071, 0.5071);
#endif

vec3 survey_at(vec2 world_xz) {
	return texture(trail_survey,world_xz/vec2(434.4,325.8)+.5).rgb;
}

float trail_hash(vec2 key) {
	vec3 h=fract(key.xyx*vec3(.1031,.1030,.0973));
	h+=dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}

float trail_noise(vec2 point) {
	vec2 cell=floor(point);
	vec2 f=fract(point);
	f=f*f*(3.-2.*f);
	return mix(mix(trail_hash(cell),trail_hash(cell+vec2(1.,0.)),f.x),
	           mix(trail_hash(cell+vec2(0.,1.)),trail_hash(cell+vec2(1.)),f.x),f.y);
}

float tread_cover(vec2 p,float verge,float bank) {
	float blend=clamp(.64*fwidth(verge),.19,.78);
	if (verge < -.80) return 1.;
	if (verge > .80) return 0.;
	// Thin tongues of grass and sediment bite into the shoulder in discrete
	// islands. At atlas zoom the screen-space footprint integrates the verge.
	float bites=trail_noise(p*1.64+bank*1.3);
	float grit=trail_noise(p*4.9+vec2(8.6,2.1));
	float waver=(bites-.5)*.38+(grit-.5)*.11;
	float cut=smoothstep(.60,.81,bites)*.20;
	return 1.-smoothstep(-blend,blend,verge+waver+cut);
}

vec3 tread_material(vec3 field,vec2 p,vec3 survey,float cover,float verge,
		vec3 bed,vec3 exposure,vec3 soil_scan,float marsh,float sand,float snow,float damp) {
	if (cover<=.001) return field;
	mat2 angle=mat2(vec2(.88,.475),vec2(-.475,.88));
	vec2 uv=angle*p*.165+(bed.rg-.5)*.16+(exposure.gr-.5)*.25;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// The 16-slot GLES path uses the same material zones with procedural grit.
	vec2 cell=uv*35.;
	float speck=trail_hash(floor(cell));
	vec2 local=fract(cell)-.5;
	local.x+=.20*(speck-.5);
	float chip=length(local*vec2(.84,1.54));
	float face=(1.-smoothstep(.16,.32,chip))*smoothstep(.65,.92,speck);
	vec3 grain=vec3(trail_noise(uv*14.),face,face*.66);
	vec3 deposit=vec3(trail_noise(p*.91),0.,0.);
#else
	vec3 grain=texture(trail_gravel,uv).rgb;
	// Nonparallel projection and unequal scales keep outcrops from repeating
	// down the length of a road. Larger slabs occur near the shoulder.
	vec2 second=mat2(vec2(.33,-.944),vec2(.944,.33))*p*.076+(exposure.bg-.5)*.41;
	vec3 deposit=texture(trail_gravel,second+vec2(.36,.18)).rgb;
#endif
	float wet=smoothstep(.16,.76,max(marsh,damp*.91))*(1.-snow);
	float ochre=smoothstep(.24,.83,sand)*(1.-wet*.86);
	float shoulder=smoothstep(-.89,-.10,verge);
	float patch=grain.r*.64+deposit.r*.36;
	float dry=.37+.23*smoothstep(.25,.79,patch)+survey.b*.065;
	float wet_silt=smoothstep(.25,.78,deposit.r*.54+grain.r*.46);
	vec3 soil=mix(LOAM,DUST,dry);
	vec3 river_earth = mix(mix(WET_PEAT,LOAM,.30),mix(RIVER_SHINGLE,DUST,.15),.34+.24*wet_silt);
	soil=mix(soil,river_earth,wet);
	soil=mix(soil,mix(SAND_CUT,SAND_GRIT,.20+.59*dry),ochre);
	vec3 frozen=mix(SNOW_SLATE,SNOW_ICE,.28+.21*dry+.13*bed.r);
	soil=mix(soil,frozen,snow);

	// Dark bands are water-soaked pockets and broken trails of rubbed earth.
	// The two runs are drawn at unequal strengths by the survey, then fade
	// in and out as the soil changes. Scrub the inside of selected verges.
	float seep=(1.-smoothstep(.38,.49,patch))*wet;
	float run=smoothstep(.07,.52,survey.g)*(.31+.69*smoothstep(.33,.64,deposit.r));
	float lip_roll=shoulder*smoothstep(.40,.65,grain.r);
	soil*=1.-(.057*seep+.17*run)*mix(1.,.28,snow);
	soil=mix(soil,field,.26*lip_roll*(1.-snow));

	// Group grey or pale scree in particular pockets. Sides retain the dark
	// edge baked by the gravel painter, giving each exposed slab a local lip.
	float cluster=smoothstep(.30,.67,.42*survey.b+.32*deposit.r+.26*bed.b);
	float faces=max(grain.g*(.39+.61*cluster),deposit.g*(.23+.43*shoulder));
	float sides=max(max(grain.b-grain.g*.75,0.)*(.48+.52*cluster),
	                max(deposit.b-deposit.g*.75,0.)*(.30+.43*shoulder));
	soil*=1.-sides*mix(.30,.12,snow);
	vec3 flake=mix(DUST*1.09,RIVER_SHINGLE*1.34,wet);
	flake=mix(flake,SAND_GRIT*1.17,ochre);
	flake=mix(flake,SNOW_ICE,snow);
	soil=mix(soil,flake,clamp(faces*(.27+.18*shoulder),0.,.49));
	float earth_grain = dot(soil_scan,vec3(.26,.56,.18));
	soil *= mix(.84,1.14,smoothstep(.048,.142,earth_grain));
	return mix(field,soil,cover*.974);
}
