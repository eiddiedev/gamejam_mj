shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D stone_wash : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weather_mask : repeat_enable, filter_linear_mipmap;
uniform bool separate_stones = false;
uniform vec4 dark_joint : source_color = vec4(.155,.19,.18,1.);
uniform vec4 cut_sand : source_color = vec4(.74,.64,.43,1.);
uniform vec4 lichen : source_color = vec4(.48,.56,.32,1.);
uniform vec4 moss_earth : source_color = vec4(.30,.28,.19,1.);
uniform vec4 moss_foot : source_color = vec4(.20,.33,.25,1.);
varying vec3 p_world;
varying vec3 n_world;

void vertex() {
	p_world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	n_world = normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

float rand_cell(vec2 p) {
	vec3 v=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	return fract(dot(v, v.yzx+33.33)*(v.x+v.z));
}

void fragment(){
	vec3 p=p_world;
	vec3 n=normalize(n_world);
	vec3 an=abs(n);
	vec2 plane=an.y>.67?p.xz:(an.x>an.z?p.zy:p.xy);
	vec2 map_uv=separate_stones?UV:plane*.385;
	vec3 weather=texture(weather_mask,plane*.23+vec2(.29,.68)).rgb;
	vec3 broad=texture(weather_mask,(p.xz+vec2(.41,-.64)*p.y)*.112).rgb;
	vec3 base=texture(stone_wash,map_uv).rgb;
	if (separate_stones){
		// The block tint is constant on a single face. The original atlas and
		// its own local orientation continue through all its bevels and chips.
		base *= .42 + 1.16*COLOR.rgb;
		float rim=smoothstep(.32,.49,UV2.x)*(1.-smoothstep(.55,.69,UV2.x));
		float broken=rim*smoothstep(.40,.64,weather.r*.56+broad.b*.44);
		base=mix(base,cut_sand.rgb*(.66+.42*weather.b),broken*.75);
		if(UV2.x>.67){
			float tufts=smoothstep(.34,.66,.58*weather.b+.42*broad.g);
			vec3 peat=mix(moss_earth.rgb,moss_foot.rgb,.68);
			vec3 moss=mix(peat,lichen.rgb,tufts*.84+.14);
			base=moss*(.64+.69*COLOR.g+.28*weather.g);
		}
	} else {
		// Broad slate courses, each with a different mineral wash. The chipped
		// mortar edges open in the damp bands and disappear under intact render.
		vec2 q=plane;
		float scallop=(weather.b-.5)*.12+.018*sin(q.x*4.5+p.y*.8);
		float course=(q.y+scallop)/.48;
		float row=floor(course);
		float block=q.x/(1.06+.13*sin(row*1.53)) + mod(row,2.)*.49;
		block+=.21*sin(row*3.12)+.041*(weather.g-.5);
		vec2 cell=floor(vec2(block,course));
		float id=rand_cell(cell);
		base=mix(base,base*vec3(1.25,1.07,.78),smoothstep(.64,.96,id)*.65);
		base*=.75+.53*id;
		vec2 unit=fract(vec2(block,course));
		vec2 aa=max(fwidth(vec2(block,course)),vec2(.001));
		vec2 dist=min(unit,1.-unit);
		float edge_x=1.-smoothstep(.008,.026+aa.x*.65,dist.x);
		float edge_y=1.-smoothstep(.014,.035+aa.y*.62,dist.y);
		float patch=smoothstep(.24,.57,broad.r*.61+weather.g*.39);
		float bed=max(edge_x,edge_y)*(.37+patch*.57);
		base=mix(base,dark_joint.rgb,bed);
		float shell=(1.-smoothstep(.028,.081+aa.y,unit.y))*(1.-edge_y)
			*(.32+.68*id)*smoothstep(.40,.68,weather.b);
		base=mix(base,cut_sand.rgb,shell*.38);
	}
	float damp=smoothstep(.48,.70,broad.r*.66+weather.r*.34);
	float growth=smoothstep(.40,.63,broad.g*.57+weather.g*.43+.13*max(n.y,0.));
	float live=separate_stones ? (1.-step(.67,UV2.x)) : 1.;
	base*=1.-.22*damp;
	base=mix(base,mix(moss_foot.rgb,lichen.rgb,weather.b),growth*live*(.26+.44*max(n.y,0.)));
	ALBEDO=base;
	ROUGHNESS=.96;
}
