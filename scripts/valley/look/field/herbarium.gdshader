shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

// The UVs run from one plant's crown to the tip of each attached blade.
uniform vec4 fern_heart : source_color = vec4(.16,.31,.27,1.);
uniform vec4 fern_leaf : source_color = vec4(.34,.49,.37,1.);
uniform vec4 fern_light : source_color = vec4(.60,.68,.49,1.);
uniform vec4 sedge_heart : source_color = vec4(.24,.34,.27,1.);
uniform vec4 sedge_leaf : source_color = vec4(.46,.54,.37,1.);
uniform vec4 sedge_tip : source_color = vec4(.66,.67,.46,1.);
varying vec3 lifted_normal;
varying float stand;
varying float floodplain;
uniform vec4 dry_margin : source_color = vec4(.62,.50,.32,1.);
uniform vec4 wet_patina : source_color = vec4(.20,.39,.33,1.);
uniform bool responsive_verge = false;
uniform vec3 walker_feet;
uniform vec3 walker_trail;

void vertex() {
	lifted_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec2 seed = MODEL_MATRIX[3].xz;
	stand = fract(sin(dot(seed,vec2(.1873,.7119))) * 819.31);
	// The valley water datum falls downstream; low floodplain and sheltered
	// hollow vegetation retain more of the blue-green moisture wash.
	float water_y = 2.4-seed.y/60.0;
	float flood_height = MODEL_MATRIX[3].y-water_y;
	floodplain = (1.-smoothstep(.5,4.1,flood_height))*(.78+.22*cos(dot(seed,vec2(.091,.141))));
	float form = fract(stand*2.87+COLOR.g*1.67);
	VERTEX.xz *= .84+.28*form;
	float wind_angle = (stand+COLOR.g*.29)*6.283185;
	float lean = mix(.060,.021,COLOR.r)*UV.y*UV.y;
	VERTEX.xz += vec2(cos(wind_angle),sin(wind_angle))*lean;
	VERTEX.y *= mix(.89,1.11,stand);
	if (responsive_verge) {
		vec2 track = walker_feet.xz - walker_trail.xz;
		float along = clamp(dot(seed - walker_trail.xz, track) / max(dot(track, track), .001), 0., 1.);
		vec3 contact = mix(walker_trail, walker_feet, along);
		vec2 away = seed - contact.xz;
		float distance_to_track = length(away);
		float pressed = (1. - smoothstep(.16, .91, distance_to_track))
			* (1. - smoothstep(.26, .84, abs(contact.y - MODEL_MATRIX[3].y)))
			* mix(.5, 1., along);
		vec2 push = away / max(distance_to_track, .08);
		// Keep crowns anchored while the flexible upper blade parts and lowers.
		vec3 bend = vec3(push.x * .48, -.32, push.y * .48) * pressed * UV.y * UV.y;
		vec3 axis_x = MODEL_MATRIX[0].xyz;
		vec3 axis_y = MODEL_MATRIX[1].xyz;
		vec3 axis_z = MODEL_MATRIX[2].xyz;
		VERTEX += vec3(dot(bend, axis_x) / dot(axis_x, axis_x),
			dot(bend, axis_y) / dot(axis_y, axis_y), dot(bend, axis_z) / dot(axis_z, axis_z));
	}
}

void fragment() {
	float sedge = COLOR.r;
	float age = clamp(.56*COLOR.g+.44*stand,0.,1.);
	float v = UV.y;
	float x = UV.x*2.-1.;
	float phase = fract(stand+COLOR.b*.81);
	vec3 root = mix(fern_heart.rgb,sedge_heart.rgb,sedge);
	vec3 blade = mix(fern_leaf.rgb,sedge_leaf.rgb,sedge);
	vec3 tip = mix(fern_light.rgb,sedge_tip.rgb,sedge);
	blade = mix(blade,wet_patina.rgb,floodplain*(.13+.24*phase));
	blade *= mix(vec3(.96,1.0,1.0),vec3(1.24,1.08,.81),age);
	blade *= .85+.22*age;
	float reach = smoothstep(.10,.78,v);
	vec3 wash = mix(root,blade,reach);
	wash = mix(wash,tip,smoothstep(.48,1.0,v)*(.22+.34*age));
	float rib_axis = x+.058*sin(v*8.+phase*4.);
	float fold = smoothstep(-.09,.09,rib_axis);
	wash *= mix(.82,1.06,fold);
	// Pale raised midrib and just three or four directional pairs of vein
	// strokes stay readable when the whole leaf is only a handful of pixels.
	float rib = 1.-smoothstep(.04,.17,abs(rib_axis));
	wash = mix(wash,tip,rib*(.48-.24*v)*smoothstep(.08,.28,v));
	float pinna = abs(fract(v*(3.+floor(phase*1.9))-abs(rib_axis)*.61 + .13)-.5);
	float stroke = (1.-smoothstep(.029,.123,pinna))*smoothstep(.08,.28,abs(x))*(1.-sedge);
	wash = mix(wash,root,stroke*.42*smoothstep(.20,.39,v)*(1.-smoothstep(.86,1.,v)));
	// Frayed ochre tips belong to individual older blades. Damp colonies
	// keep almost all of their tips green.
	float mature = smoothstep(.73+.13*floodplain,.96,phase);
	float fray = smoothstep(.71+.10*abs(x),.97,v)*mature;
	ALBEDO = mix(wash,dry_margin.rgb,.83*fray);
	vec3 world_n = normalize(lifted_normal);
	NORMAL = normalize(mat3(VIEW_MATRIX)*world_n);
	ROUGHNESS = .98;
}
