shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

uniform vec4 thalweg : source_color = vec4(.125, .285, .322, 1.);
uniform vec4 shelf : source_color = vec4(.318, .490, .465, 1.);
uniform vec4 silt : source_color = vec4(.345, .426, .333, 1.);
uniform vec4 skylight : source_color = vec4(.59, .737, .715, 1.);
uniform vec4 foam : source_color = vec4(.783, .825, .730, 1.);
uniform vec4 foot_ripples[6];
uniform sampler2D solid_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying vec2 world_xz;
varying float water_y;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	world_xz = p.xz;
	water_y = p.y;
}

float hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(.1031,.1030,.0973));
	v += dot(v,v.yxz+33.33);
	return fract((v.x+v.y)*v.z);
}

float wash(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}

// A travelling packet contains one or two short, bowed highlights. Packing
// each packet inside a rotated cell keeps the strokes broken at every zoom.
float glint_packet(vec2 world, vec2 flow, float clock, float drift, float scale, float seed) {
	mat2 turn = mat2(vec2(.809,-.588),vec2(.588,.809));
	vec2 p = turn * world / scale;
	vec2 id = floor(p);
	float pick = hash(id + seed);
	vec2 offset = vec2(hash(id+seed+17.),hash(id+seed+61.))-.5;
	float cycle = fract(clock * mix(.16,.28,pick) + hash(id+seed+91.));
	vec2 dr = turn * flow;
	vec2 centre = .5 + offset*.31 + dr * (cycle-.5)*.25*drift;
	vec2 local = (fract(p)-centre)*scale;
	float x = dot(local,vec2(-dr.y,dr.x));
	float y = dot(local,dr);
	float span = scale*mix(.125,.265,pick);
	float taper = 1.-smoothstep(.46,1.,abs(x)/span);
	float curve = y - (x/span)*(x/span)*scale*.050 + x*(pick-.5)*.36;
	float width = scale*.012 + min(length(fwidth(world))*.43,.022);
	float crest = exp(-pow(curve/width,2.));
	float echo = exp(-pow((curve + scale*.075)/(width*.70),2.));
	return (crest + echo*.43*smoothstep(.48,.73,pick))*taper*smoothstep(.0,.20,cycle)
		*(1.-smoothstep(.73,1.,cycle))*smoothstep(.16,.6,pick);
}

vec4 stream_swell(vec2 p, float swirl) {
	float crosswind = p.x*1.55 + p.y*2.4 + swirl*3.5;
	float running = p.y*4.9 - p.x*1.6 + 2.2*sin(p.x*.96+p.y*.41) + swirl;
	float windlet = p.x*5.5 + p.y*8.1 + 1.45*sin(p.x*2.+p.y*1.2);
	return vec4(.017*cos(crosswind)+.010*cos(running), .021*cos(running)+.009*cos(windlet),
		wash(p*vec2(.24,.35) + vec2(swirl,-swirl)), sin(running));
}

void fragment() {
	float bed = UV2.x;
	vec2 flow = UV / max(length(UV), .001);
	float oxbow = clamp(UV2.y,0.,1.);
	float current = mix(.53,.195,oxbow);
	float swirl = wash(world_xz*.21 + vec2(.03,-.02)*sin(TIME*.11))*2.;
	// Two overlapping flow periods prevent a curved reach stretching its
	// texture over time. They reset while the other period is fully visible.
	float phase = fract(TIME/6.);
	vec2 p = world_xz - flow*(phase-.5)*6.*current;
	vec2 q = world_xz - flow*(fract(phase+.5)-.5)*6.*current;
	vec4 swell = mix(stream_swell(p,swirl),stream_swell(q,swirl),abs(phase*2.-1.));
	float light_patch = swell.z;
	float broken = smoothstep(.43,.70,light_patch);
	float drift = mix(1.,.48,oxbow);
	float crests = glint_packet(world_xz,flow,TIME,drift,3.8,21.);
	float fine = glint_packet(world_xz+5.2,flow,TIME,drift,2.17,82.)*.61;
	float distant = smoothstep(.055,.35,length(fwidth(world_xz)));
	crests *= 1. - distant*.86;
	fine *= 1. - distant;

	float raw_depth = textureLod(solid_depth, SCREEN_UV, 0.).r;
	vec3 ndc = vec3(SCREEN_UV*2.-1., raw_depth);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ndc.z = raw_depth*2.-1.;
#endif
	vec4 view = INV_PROJECTION_MATRIX*vec4(ndc,1.);
	vec4 behind = INV_VIEW_MATRIX*vec4(view.xyz/view.w,1.);
	// Stones, piers, roots and the passing boot interrupt this line even when
	// they're separate from the terrain mesh.
	float submerged = clamp(water_y - behind.y, 0., max(bed,0.));
	float shore = (1. - smoothstep(.025,.23,submerged)) * smoothstep(.008,.04,bed);
	float bank_line = shore * (.17 + .50*smoothstep(.40,.75,light_patch + swell.w*.13));
	float deep = smoothstep(.10,1.70,bed);
	vec3 bank_color = mix(shelf.rgb, silt.rgb, oxbow*.65);
	vec3 color = mix(bank_color, thalweg.rgb*mix(1.,.72,oxbow), deep*.91);
	float sky_wash = .026 + light_patch*.073 + broken*.018;
	color = mix(color,skylight.rgb,sky_wash);
	float ripples = 0.;
	float troughs = 0.;
	vec2 ripple_normal = vec2(0.);
	for (int i=0; i<6; i++) {
		vec4 step = foot_ripples[i];
		if (step.w > 0.) {
			float age = step.z;
			vec2 offset = world_xz - step.xy - flow*(age*current*.28);
			vec2 across = vec2(-flow.y,flow.x);
			vec2 radial = offset / max(length(offset),.001);
			float stretched = dot(offset,flow)/(1.+age*current*.29);
			float r = length(vec2(stretched,dot(offset,across)));
			r += age*.021*sin(dot(radial,vec2(2.35,1.87))*2.8+dot(step.xy,vec2(.84,-.35)));
			float radius = .055 + age*.75;
			if (r < radius+.19 && r > radius-.38) {
				float width = .034 + age*.022;
				float crest = exp(-pow((r-radius)/width,2.));
				float echo = exp(-pow((r-radius+.13)/(width*.84),2.));
				float life = step.w * (1.-smoothstep(.42,1.65,age)) * smoothstep(0.,.08,age+.02);
				float shoulder = .50 + .50*smoothstep(-.55,.75,dot(radial,across)
					+ sin(dot(radial,vec2(3.1,1.9))+step.x*.57)*.57);
				life *= shoulder;
				ripples += (crest + echo*.41)*life;
				troughs += exp(-pow((r-radius+.062)/(width*1.2),2.))*life;
				ripple_normal += offset / max(r,.01) * (crest-echo*.58)*life;
			}
		}
	}
	color = mix(color,skylight.rgb,crests*.32 + fine*.18);
	color *= 1.-clamp(troughs*.29,0.,.32);
	color = mix(color,foam.rgb,clamp(bank_line*.53 + ripples*.93,0.,.95));
	ALBEDO = color * (1. - .11*deep);
	EMISSION = skylight.rgb * min(ripples,1.)*.052;
	// Broader unresolved waves at atlas scale suppress subpixel specular shimmer.
	vec2 slope = swell.xy * mix(2.1, .7, distant);
	vec3 n = normalize(vec3(slope.x+ripple_normal.x*.20,1.,slope.y+ripple_normal.y*.20));
	NORMAL = normalize(mat3(VIEW_MATRIX)*n);
	float smooth_water = deep * (.72 + .28*light_patch);
	ROUGHNESS = mix(.40, .235, smooth_water) + distant*.12;
	SPECULAR = mix(.56, .68, deep);
	// Gravel and the submerged portion of a boot stay visible at the ford.
	float opacity = mix(.34,.89,smoothstep(.0,.94,submerged));
	opacity = mix(opacity,.91,clamp(ripples*.95 + troughs*.40 + bank_line*.39,0.,1.));
	ALPHA = opacity * smoothstep(0.,.022,bed);
}
