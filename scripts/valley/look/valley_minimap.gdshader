shader_type canvas_item;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 map_center = vec2(.5);
uniform vec2 map_span = vec2(1.);
uniform bool has_regions = false;
uniform sampler2D access_mask : filter_linear, repeat_disable;
uniform bool circular = false;
uniform bool map_ready = false;
uniform vec4 outside_ink : source_color = vec4(.105,.159,.145,1.);

float value(vec3 paint) {
	return dot(paint, vec3(.24,.64,.12));
}

float grain(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * .1031);
	p += dot(p,p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec2 local = UV - .5;
	vec2 at = map_center + local*map_span;
	float map_edge = min(min(at.x,1.-at.x),min(at.y,1.-at.y));
	float radius = length(local);
	vec3 paper = outside_ink.rgb;
	if (map_ready && map_edge >= 0.) {
		vec3 paint = texture(atlas,at).rgb;
		vec2 tap = max(1.2 / vec2(textureSize(atlas,0)),fwidth(at) * .75);
		float current = value(paint);
		float nearby = max(
			max(value(texture(atlas,at + vec2(tap.x,0.)).rgb),value(texture(atlas,at - vec2(tap.x,0.)).rgb)),
			max(value(texture(atlas,at + vec2(0.,tap.y)).rgb),value(texture(atlas,at - vec2(0.,tap.y)).rgb))
		);
		float line = smoothstep(.04,.22,nearby - current);
		float swatch = current * 10.;
		float wash = (floor(swatch) + smoothstep(.23,.77,fract(swatch))) * .1 - current;
		float ochre = smoothstep(.008,.17,paint.r - paint.g);
		float water = smoothstep(.022,.106,paint.b - paint.r);
		float chalk = smoothstep(.61,.87,current) * (1. - ochre);
		float leaves = smoothstep(.049,.128,paint.g - paint.r) * smoothstep(.13,.28,paint.g - paint.b);
		vec3 indigo = vec3(.17,.24,.27);
		vec3 parchment = vec3(.94,.80,.57);
		paper = mix(paint,mix(indigo,parchment,current),.22);
		paper = mix(paper,vec3(current*.93+.19,current*.63+.065,current*.48+.063),ochre*.70);
		paper = mix(paper,vec3(current*.40+.09,current*.61+.10,current*.47+.095),leaves*.57);
		paper = mix(paper,vec3(current*.34+.03,current*.65+.094,current*.70+.12),water*.73);
		paper = mix(paper,vec3(current*.71+.18,current*.76+.12,current*.82+.125),chalk*.86);
		paper += wash * .55;
		paper = mix(paper,vec3(.08,.12,.115),line * .52);
		float fibers = grain(floor(at * vec2(textureSize(atlas,0)) * 1.6)) - .5;
		paper += fibers * .034;
		if (has_regions) {
			float light = smoothstep(0.,1.,texture(access_mask,at).r);
			paper = mix(vec3(value(paper)*.79+.035),paper,light);
		}
		paper = mix(outside_ink.rgb,paper,smoothstep(0.,.004,map_edge));
	}
	float opacity = 1.;
	if (circular) {
		paper *= mix(1.05,.79,smoothstep(.31,.50,radius));
		opacity = 1.-smoothstep(.50-max(fwidth(radius),.0001),.50,radius);
	}
	COLOR = vec4(paper,opacity);
}
