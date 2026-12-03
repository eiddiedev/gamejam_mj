shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec2 ground;

float hash21(vec2 v) {
	vec3 p = fract(vec3(v.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), u.x),
			mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + 1.0), u.x), u.y);
}

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float wear = value_noise(ground * 0.71);
	float chips = value_noise(ground * 4.6);
	float grit = value_noise(ground * 25.0);
	// Long weathered slabs. A shallow joint provides scale without competing with hit marks.
	vec2 slab = ground / vec2(4.8, 2.5) + 0.013 * (chips - 0.5);
	slab.x += 0.43 * mod(floor(slab.y), 2.0);
	vec2 dist = 0.5 - abs(fract(slab) - 0.5);
	float seam = min(dist.x * 4.8, dist.y * 2.5);
	float joint = (1.0 - smoothstep(0.008, 0.026 + fwidth(seam), seam)) * (0.40 + 0.6 * wear);
	vec3 slate = mix(vec3(0.076, 0.087, 0.098), vec3(0.105, 0.115, 0.119), hash21(floor(slab)));
	ALBEDO = slate * (0.78 + 0.20 * wear + 0.18 * chips + 0.12 * grit - 0.22 * joint);
	ROUGHNESS = 0.93;
	SPECULAR = 0.13;
}
