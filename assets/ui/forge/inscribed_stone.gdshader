shader_type spatial;
render_mode cull_disabled, unshaded;

// Original floodgate.blend wall, rendered without its copper pictographs.
// Its baked oblique illumination already includes the four lights and its real relief.
uniform sampler2D mural_stone : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool incision = false;
uniform bool highlighted = false;
uniform float quarry_variant = 0.0;
uniform vec3 tablet_offset = vec3(0.0);
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
varying vec3 quarry;
varying vec3 normal_world;

void vertex() {
	quarry = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - tablet_offset;
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 normal = normalize(normal_world);
	// Carry the bedding around the broken side rather than stretching one row down it.
	vec2 p = quarry.xz + normal.xz * max(0., -.15 - quarry.y) * .78;
	if (quarry_variant > .5) { p.x = -p.x; }
	if (quarry_variant > 1.5) { p.y = -p.y; }
	vec2 uv = vec2(.5,.50) + p * vec2(.128,.32);
	vec3 wall = texture(mural_stone, uv).rgb;
	vec3 key = normalize(vec3(.74,.37,-.56));
	float facing = dot(normal,key);
	if (incision) {
		// Dark lodged sediment on the lee side; the opposing V-cut catches the same
		// pale mineral light as the original copper-filled outlines on the wall.
		float sunward = smoothstep(-.16,.94,facing);
		float grain = dot(wall,vec3(.30,.58,.12));
		vec3 bed = wall * .30 + vec3(.006,.003,.0015);
		vec3 exposed = mix(vec3(.42,.30,.21),vec3(.91,.70,.47),smoothstep(.02,.49,grain));
		vec3 facet = mix(bed,exposed,pow(sunward,1.36));
		if (highlighted) {
			facet = mix(vec3(.14,.059,.016),vec3(.84,.47,.16),sunward);
		}
		vec3 chalk = mix(vec3(.39,.34,.27),vec3(.88,.77,.59),sunward);
		ALBEDO = mix(chalk,facet,reveal);
	} else {
		// Normalize at the flat face. Only the carved frame and fracture facets
		// need extra directional relief over the baked opening illumination.
		float carving = clamp(1.0 + .98*(facing-key.y), .30, 1.48);
		float patina = 1.0 - .18*smoothstep(.04,.40,max(0.,-.15-quarry.y));
		ALBEDO = wall * carving * patina * reveal;
	}
}
