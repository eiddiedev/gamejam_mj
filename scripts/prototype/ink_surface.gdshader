shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_back;

#include "res://scripts/prototype/ink_common.gdshaderinc"

uniform vec4 albedo : source_color = vec4(0.45, 0.55, 0.5, 1.0);
uniform vec4 albedo_alt : source_color = vec4(0.5, 0.5, 0.45, 1.0);
uniform vec4 ink_color : source_color = vec4(0.05, 0.07, 0.08, 1.0);
// 0 plain, 1 stone, 2 bark, 3 ground
uniform int pattern = 0;
uniform float pattern_scale = 1.0;
uniform float block_jitter = 0.0;
uniform bool box_edges = false;
uniform float edge_width = 0.024;
uniform float tone_variation = 0.16;
uniform vec3 alt_center = vec3(0.0);
uniform float alt_radius = 0.0;
uniform float ink_amount = 1.0;

varying vec3 v_world;
varying vec3 v_wnormal;
varying vec3 v_local;
varying vec3 v_scale;
varying vec3 v_origin;

void vertex() {
	v_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_origin = MODEL_MATRIX[3].xyz;
	v_local = VERTEX;
	if (block_jitter > 0.0) {
		VERTEX += ink_corner_jitter(VERTEX, v_origin, block_jitter) / v_scale;
	}
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 plane_uv() {
	vec3 n = abs(v_wnormal);
	if (n.y > n.x && n.y > n.z) {
		return v_world.xz;
	}
	if (n.x > n.z) {
		return v_world.zy;
	}
	return v_world.xy;
}

float box_edge(float boil) {
	vec3 d = (vec3(0.5) - abs(v_local)) * v_scale;
	float mn = min(d.x, min(d.y, d.z));
	float mx = max(d.x, max(d.y, d.z));
	float mid = d.x + d.y + d.z - mn - mx;
	float w = edge_width * (0.65 + 0.7 * ink_noise(v_world.xz * 2.5 + v_world.y * 1.9 + boil * 0.7));
	float aa = max(fwidth(mid), 0.004);
	return 1.0 - smoothstep(w * 0.6, w + aa, mid);
}

float stone_marks(vec2 p) {
	vec2 sp = p * pattern_scale;
	vec2 q = sp * 1.35 + vec2(ink_fbm(sp * 1.8), ink_fbm(sp * 1.8 + 4.3)) * 0.45;
	vec2 w = ink_worley(q);
	float edge_d = w.y - w.x;
	float crack = 1.0 - smoothstep(0.01, 0.032 + fwidth(edge_d), edge_d);
	crack *= smoothstep(0.56, 0.68, ink_noise(sp * 0.9 + 3.1));

	// Subtle horizontal chisel/weathering hatching on vertical faces.
	float vert_face = 1.0 - smoothstep(0.5, 0.85, abs(v_wnormal.y));
	float hcoord = p.y * 6.5 + ink_noise(sp * 2.2) * 1.1;
	float hline = 1.0 - smoothstep(0.03, 0.09 + fwidth(hcoord) * 0.5, abs(fract(hcoord) - 0.5));
	hline *= smoothstep(0.55, 0.75, ink_noise(vec2(p.x * 1.4, floor(hcoord) * 0.7)));
	return max(crack * 0.9, hline * vert_face * 0.42);
}

float bark_marks(vec2 uv) {
	float warp = ink_fbm(vec2(uv.x * 2.2, uv.y * 0.8));
	float lines = abs(fract(uv.x * 4.5 + warp * 2.4) - 0.5);
	float l = 1.0 - smoothstep(0.04, 0.11, lines);
	l *= smoothstep(0.28, 0.52, ink_noise(vec2(uv.x * 3.0, uv.y * 0.7) + 9.0));
	return l;
}

float ground_marks(vec2 p, float moss) {
	// Organic sketchy contour wisps & scattered tiny pebbles (no regular grid).
	vec2 q = p * pattern_scale * 0.65;
	float n = ink_fbm(q * 2.2);
	float wisp = 1.0 - smoothstep(0.008, 0.026, abs(n - 0.52));
	wisp *= smoothstep(0.58, 0.74, ink_noise(q * 3.5 + 7.2)) * moss * 0.45;
	return wisp;
}

void fragment() {
	float boil = floor(TIME * 6.0);
	vec3 base = albedo.rgb;
	vec2 puv = plane_uv();
	float moss = 1.0;
	if (alt_radius > 0.0) {
		float r = length(v_world.xz - alt_center.xz) + (ink_fbm(v_world.xz * 0.75) - 0.5) * 1.8;
		moss = smoothstep(alt_radius * 0.55, alt_radius, r);
		base = mix(albedo_alt.rgb, base, moss);
	}
	float tone = ink_hash3(floor(v_origin * 1.7));
	float mott = ink_fbm(puv * 0.45);
	float blotch = smoothstep(0.32, 0.68, ink_fbm(puv * 0.9 + vec2(3.1, 7.4)));
	base *= 1.0 + (tone - 0.5) * tone_variation + (mott - 0.5) * tone_variation;
	base = mix(base * 0.91, base * 1.06, blotch);

	float ink = 0.0;
	if (pattern == 1) {
		ink = stone_marks(puv);
	} else if (pattern == 2) {
		ink = bark_marks(UV);
	} else if (pattern == 3) {
		ink = ground_marks(puv, moss);
	}
	if (box_edges) {
		ink = max(ink, box_edge(boil) * 0.82);
	}
	ALBEDO = mix(base, ink_color.rgb, clamp(ink * ink_amount, 0.0, 1.0));
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float band = ink_bands(ndl * ATTENUATION);
	// Crisp warm rim highlight when a point light (campfire) grazes an edge (e.g. tree trunk & inner curb).
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float warm_light = clamp((LIGHT_COLOR.r - LIGHT_COLOR.b) * 2.0, 0.0, 1.0);
	float rim = smoothstep(0.32, 0.46, fresnel * ndl * ATTENUATION * 2.4) * warm_light * 0.85;
	// Subtle ink cross-hatching in the mid-shadow transition.
	vec2 hc = FRAGCOORD.xy * 0.24;
	float hatch = 1.0 - smoothstep(0.06, 0.16, abs(fract((hc.x + hc.y * 0.65)) - 0.5));
	float in_shadow = (1.0 - smoothstep(0.08, 0.25, ndl * ATTENUATION)) * smoothstep(0.01, 0.08, ATTENUATION);
	float light_mod = band * (1.0 - hatch * in_shadow * 0.22) + rim;
	DIFFUSE_LIGHT += LIGHT_COLOR * light_mod / PI;
}
