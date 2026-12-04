shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

#include "res://scripts/prototype/ink_common.gdshaderinc"

uniform vec4 fill_a : source_color = vec4(0.34, 0.52, 0.38, 1.0);
uniform vec4 fill_b : source_color = vec4(0.48, 0.64, 0.45, 1.0);
uniform vec4 ink_color : source_color = vec4(0.05, 0.07, 0.07, 1.0);
// 0 = grass blades, 1 = broad leaves
uniform int kind = 0;
uniform float line_width = 0.022;

varying float v_seed;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	v_seed = ink_hash3(floor(o * 13.0)) * 97.0;
	float boil = floor(TIME * 5.0);
	float sway = (ink_hash2(vec2(v_seed, boil)) - 0.5) * 0.035;
	VERTEX.x += sway * (1.0 - UV.y);
}

void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y);
	float id = -1.0;
	float edge = 0.0;
	float px_scale = max(length(fwidth(p)), 0.004);
	float lw = max(line_width, px_scale * 1.15);

	if (kind == 0) {
		for (int i = 0; i < 6; i++) {
			float fi = float(i);
			float bx = 0.16 + 0.68 * (fi + 0.35 * ink_hash2(vec2(fi, v_seed))) / 6.0;
			float h = 0.55 + 0.42 * ink_hash2(vec2(fi + 3.1, v_seed));
			float lean = (ink_hash2(vec2(fi + 7.7, v_seed)) - 0.5) * 0.85;
			float t = p.y / h;
			if (t >= 0.0 && t < 1.0) {
				float cx = bx + lean * t * t;
				float w = 0.095 * pow(1.0 - t, 0.72) + 0.006;
				float d = abs(p.x - cx) - w;
				if (d < 0.0) {
					id = fi;
					edge = smoothstep(-lw * 1.1, -lw * 0.35, d);
				}
			}
		}
	} else {
		for (int i = 0; i < 5; i++) {
			float fi = float(i);
			float a = mix(0.4, 2.75, (fi + ink_hash2(vec2(fi, v_seed)) * 0.55) / 5.0);
			float len = 0.42 + 0.16 * ink_hash2(vec2(fi + 2.0, v_seed));
			float wid = len * 0.36;
			vec2 q = p - vec2(0.5, 0.03);
			vec2 dir = vec2(cos(a), sin(a));
			vec2 lp = vec2(dot(q, dir), dot(q, vec2(-dir.y, dir.x)));
			float u = lp.x / len;
			if (u > 0.0 && u < 1.0) {
				float half_w = wid * sin(u * 3.14159) * (1.0 + 0.1 * sin(u * 26.0));
				float d = abs(lp.y) - half_w;
				if (d < 0.0) {
					id = fi;
					float outline = smoothstep(-lw * 1.1, -lw * 0.35, d);
					float vein = (1.0 - smoothstep(lw * 0.2, lw * 0.45, abs(lp.y))) * step(u, 0.82);
					edge = max(outline, vein * 0.8);
				}
			}
		}
	}
	if (id < 0.0) {
		discard;
	}
	vec3 fill = mix(fill_a.rgb, fill_b.rgb, ink_hash2(vec2(id, v_seed + 1.0)));
	fill *= mix(0.76, 1.08, p.y);
	ALBEDO = mix(fill, ink_color.rgb, clamp(edge, 0.0, 1.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.2, 0.0)).xyz);
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ink_bands(ndl * ATTENUATION) / PI;
}
