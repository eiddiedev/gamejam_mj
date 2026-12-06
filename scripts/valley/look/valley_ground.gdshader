shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://scripts/valley/look/trail_surface.gdshaderinc"

uniform sampler2D moss_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D earth_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ochre_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D frost_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D moss_micro : repeat_enable, filter_linear_mipmap_anisotropic;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// Share the fine ground grain to fit the OpenGL terrain sampler budget.
#define earth_micro moss_micro
#else
uniform sampler2D earth_micro : repeat_enable, filter_linear_mipmap_anisotropic;
#endif
uniform sampler2D ochre_micro : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D frost_micro : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D peat_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D lichen_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weathering : repeat_enable, filter_linear_mipmap;
uniform sampler2D field_pen : repeat_enable, filter_linear_mipmap_anisotropic;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
uniform sampler2D plant_beds : hint_default_black, repeat_disable, filter_linear_mipmap;
#endif
uniform vec2 keep_hearth;

// Open only foreground rock that crosses the character or interaction silhouette.
uniform vec4 sight_body;
uniform vec4 sight_object;
uniform vec3 sight_eye;
varying vec3 world_point;
varying vec3 land_normal;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	land_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float sight_window(vec3 point, vec4 subject, float radius, float height_above_base) {
	vec3 offset = point - subject.xyz;
	float depth = dot(offset, sight_eye);
	vec3 across = offset - depth * sight_eye;
	// Measure above the subject's base in the camera plane so nearby footing stays solid.
	float above_base = across.y + height_above_base * (1.0 - sight_eye.y * sight_eye.y);
	return subject.w * smoothstep(.8, 1.4, depth)
		* smoothstep(0.0, .12, above_base)
		* (1.0 - smoothstep(radius * .78, radius, length(across)));
}

void fragment() {
	if (sight_body.w > .5) {
		float cut = max(sight_window(world_point, sight_body, 1.48, .92),
			sight_window(world_point, sight_object, 1.35, .50));
		float stipple = fract(sin(dot(floor(world_point.xz * 54.), vec2(12.9898,78.233))) * 43758.5453);
		if (cut > stipple) { discard; }
	}
	vec3 n = normalize(land_normal);
	vec2 p = world_point.xz;
	vec3 exposure = texture(weathering, p * 0.0061).rgb;
	vec3 bed = texture(weathering, p * 0.028 + vec2(0.19, 0.44)).rgb;
	vec2 uv = p + (bed.rg - 0.5) * 0.56;
	vec2 moss_uv = mat2(vec2(.83, .55), vec2(-.55, .83)) * uv * .48;
	vec2 silt_uv = mat2(vec2(.98, -.20), vec2(.20, .98)) * uv * .48;
	vec2 rock_uv = uv * .21;
	vec2 snow_uv = mat2(vec2(.86, -.51), vec2(.51, .86)) * uv * .17;
	float damp = clamp(UV2.x, 0.0, 1.0);
	float scarp = max(clamp(UV2.y, 0.0, 1.0), smoothstep(.23, .72, 1.0 - n.y));
	float sandstone_cover = clamp(COLOR.r + (bed.g-.5)*.10, 0.0, 1.0);
	float marsh = COLOR.g;
	float snow = smoothstep(.04, .92, COLOR.b + (bed.r-.5)*.12);
	vec3 survey = survey_at(p);
	float verge = survey.r*10.-4.;
	float road = tread_cover(p,verge,bed.b);
	// Large contiguous areas have no contribution from the other biomes. Read
	// both layers only at the painted transitions and wherever a trail exposes soil.
	snow *= 1.0 - smoothstep(.23,.80,1.0-n.y)*.82;
	bool valley_visible = sandstone_cover < .999 && snow < .999;
	bool stone_visible = snow < .999 && (sandstone_cover > .001 || scarp > .001);
	vec3 silt = vec3(0.);
	if (valley_visible || road > .001) {
		silt = texture(earth_color, silt_uv).rgb;
	}
	vec3 sandstone = vec3(0.);
	vec3 stone_detail = vec3(.5,.5,1.);
	if (stone_visible) {
		sandstone = texture(ochre_color, rock_uv).rgb;
		stone_detail = texture(ochre_micro, rock_uv).rgb;
	}
	vec3 frost = vec3(0.);
	vec3 snow_detail = vec3(.5,.5,1.);
	if (snow > .001) {
		frost = texture(frost_color, snow_uv).rgb;
		snow_detail = texture(frost_micro, snow_uv).rgb;
	}
	vec3 valley = vec3(0.);
	vec3 valley_detail = vec3(.5,.5,1.);
	if (valley_visible) {
		float bare = clamp(.14 + marsh*.42 + damp*.46 + (bed.g-.51)*1.1, 0.0, .93);
		vec3 moss = texture(moss_color, moss_uv).rgb;
		vec3 moss_detail = texture(moss_micro, moss_uv).rgb;
		valley = mix(moss, silt*vec3(.84,.87,.73), bare);
		vec3 peat = texture(peat_color, mat2(vec2(.62,.78),vec2(-.78,.62))*uv*.43).rgb;
		float understorey = smoothstep(.36,.65, exposure.r*.56 + bed.g*.44);
		float wet_litter = max(smoothstep(.14,.83,marsh)*(.53+.45*bed.g), understorey*(.25+.38*bed.b));
		vec3 lichen = texture(lichen_color, p*.035 + exposure.rg*.06).rgb;
		vec3 humus = mix(silt*vec3(.66,.71,.65), peat*vec3(.81,.79,.67), .56);
		valley = mix(valley, humus, understorey*.61);
		valley = mix(valley, lichen, (.22+understorey*.20+scarp*.46)*clamp(1.0-road,0.0,1.0));
		valley = mix(valley, peat, wet_litter);
		valley_detail = mix(moss_detail, texture(earth_micro, silt_uv).rgb, bare);
		float washed = smoothstep(.32,.78,exposure.b);
		valley *= mix(vec3(.84,.91,.83), vec3(1.10,1.08,.94), washed);
		vec3 grey_scree = vec3(dot(sandstone,vec3(.29,.53,.18))) * vec3(.62,.64,.65);
		float shale = scarp * (1.0 - sandstone_cover);
		valley = mix(valley, grey_scree, shale*.79);
		valley_detail = mix(valley_detail, stone_detail, shale*.68);
	}

	if (stone_visible && scarp > .06 && sandstone_cover > .025) {
		// World-space side projections avoid stretched grit on canyon escarpments.
		vec2 wall_uv = vec2(dot(p, normalize(vec2(.81,.59))), -world_point.y);
		vec3 face = texture(ochre_color, wall_uv*.265).rgb;
		float horizon = world_point.y*.92 + (exposure.g-.5)*2.7 + (bed.g-.5)*.35;
		float seams = smoothstep(.32,.70, sin(horizon*3.1)*.30 + sin(horizon*7.8)*.16 + .38);
		sandstone = mix(sandstone, face*mix(vec3(.94,.88,.85),vec3(1.03,1.02,1.00),seams), scarp);
	}
	vec3 ground = mix(valley, sandstone * (.89 + .24*exposure.r), sandstone_cover);
	vec3 detail = mix(valley_detail, stone_detail, sandstone_cover);
	ground = mix(ground, frost * vec3(.96,.98,1.03), snow);
	detail = mix(detail, snow_detail, snow);

	float glossy = damp * (1.0 - snow) * (1.0-road*.45);
	ground *= (1.0 - glossy * .29);
	ground *= mix(.85,1.02,smoothstep(.32,.72,exposure.g+.20*(bed.r-.5)));
	// Lay broad mineral and vegetation washes over the surveyed terrain. Relief
	// and wetland boundaries come from the atlas; photographed grit recedes.
	float moss_bank = smoothstep(.34,.62, .47*bed.g+.24*exposure.r+.29*bed.b);
	vec3 field_wash = mix(vec3(.17,.18,.10), vec3(.16,.27,.115), moss_bank);
	field_wash = mix(field_wash, vec3(.087,.173,.14), marsh*(.62+.31*bed.r));
	field_wash = mix(field_wash, vec3(.36,.18,.092), sandstone_cover);
	field_wash = mix(field_wash, vec3(.55,.67,.73), snow);
	float coverage = .52*exposure.r + .48*bed.g;
	field_wash *= .83 + .17*smoothstep(.34,.51,coverage) + .13*smoothstep(.56,.68,coverage);
	// At walking distance a single painted plate describes several hand-sized
	// objects at once. The four channels have deliberately different marks:
	// leaf litter, silt and rush lines, broken shale, and wind-combed snow.
	vec2 stroke_uv = mat2(vec2(.82,.57),vec2(-.57,.82))*p/14.6
		+ (bed.gr-.5)*.12 + (exposure.gr-.5)*.36;
	vec4 print_layer = texture(field_pen,stroke_uv);
	float wet_bank = smoothstep(.20,.78,marsh*.73 + damp*.49 + (bed.r-.5)*.29);
	float loose_rock = max(sandstone_cover,scarp*.83);
	float print_value = mix(mix(print_layer.r,print_layer.g,wet_bank),print_layer.b,loose_rock);
	print_value = mix(print_value,print_layer.a,snow);
	float dry_leaf = smoothstep(.36,.74,bed.b + (exposure.r-.5)*.54 + (print_layer.r-.5)*.85);
	float moss_edge = 1.-smoothstep(.38,.67,bed.g - dry_leaf*.22);
	vec3 litter = mix(vec3(.124,.094,.055),vec3(.21,.177,.087),dry_leaf);
	vec3 turf = mix(field_wash,litter,(1.-loose_rock)*(1.-snow)*(1.-wet_bank)*moss_edge*.56);
	vec3 field = mix(turf,ground,.44);
	// Wet peat gathers around reed rhizomes, while leaf mould and moss spread
	// underneath groups of ferns. The bed map comes from their real transforms.
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	float plant_bed = texture(plant_beds,p/vec2(434.4,325.8)+.5).r;
	float footing = smoothstep(.065,.78,plant_bed+(print_layer.r-.5)*.42);
	vec3 mould = mix(vec3(.076,.083,.043),vec3(.140,.169,.063),
		smoothstep(.32,.65,print_layer.r*.47+bed.b*.53));
	vec3 peat_wash = mix(vec3(.069,.079,.058),vec3(.096,.134,.097),print_layer.g);
	field = mix(field,mix(mould,peat_wash,wet_bank),footing*(1.-snow)*.71);
#endif
	float fan = smoothstep(.40,.69,bed.r*.75+exposure.g*.25);
	field = mix(field, vec3(.086,.127,.115)*(.8+.41*print_layer.g),
		wet_bank*(1.-snow)*fan*.48);
	float stone_band = world_point.y*.57 + dot(p, vec2(.083,-.048)) + (bed.r-.5)*1.13;
	float ledge = 1.-smoothstep(.035,.18+fwidth(stone_band),abs(fract(stone_band)-.5));
	field *= 1.-ledge*scarp*loose_rock*(1.-snow)*.24;
	vec3 furrow = mix(vec3(.38,.48,.34),vec3(.60,.48,.37),loose_rock);
	furrow = mix(furrow,vec3(.52,.64,.76),snow);
	field *= mix(vec3(1.),furrow,clamp((.49-print_value)*2.65,0.,1.));
	field *= 1.+clamp((print_value-.51)*1.54,0.,.39);
	// Trampling and ash interrupt the grass around the physical hearth. The
	// feathered margin follows the same soil survey as the surrounding meadow.
	float scuff = 1.-smoothstep(2.3,5.3,length(p-keep_hearth)+(bed.g-.5)*2.3);
	vec3 hearth_soil = mix(vec3(.122,.085,.052), vec3(.285,.216,.116),smoothstep(.28,.64,bed.r*.61+exposure.b*.39));
	ALBEDO = mix(field,hearth_soil*(.80+.50*clamp(dot(silt,vec3(.26,.56,.18)),0.,1.)),scuff*.80);
	ALBEDO = tread_material(ALBEDO,p,survey,road,verge,bed,exposure,silt,marsh,sandstone_cover,snow,damp);
	// A thin water film gathers in low patches. Keep dry gravel, rock
	// faces and powder snow matte so only wet soil takes a grazing glint.
	float film = smoothstep(.20,.84, max(glossy, marsh*.72) + (bed.g-.5)*.24);
	film *= (1.-snow) * (1.-.75*scarp);
	ALBEDO *= 1. - .12*film;
	ROUGHNESS = mix(.95 - .04*road, .44, film);
	SPECULAR = mix(.13, .42, film);

	vec2 grit = (detail.rg * 2.0 - 1.0) * mix(.28,.09,snow) * (1.-.50*road) * (1.-.30*film);
	vec3 tangent = normalize(vec3(1.,0.,0.) - n*n.x + vec3(.0001));
	vec3 bitangent = normalize(cross(tangent,n));
	vec3 bumped = normalize(n + tangent*grit.x + bitangent*grit.y);
	NORMAL = normalize((VIEW_MATRIX*vec4(bumped,0.)).xyz);
}
