// Shared helpers for the ink-illustration prototype.

float ink_hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float ink_hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453123);
}

float ink_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(ink_hash2(i), ink_hash2(i + vec2(1.0, 0.0)), u.x),
		mix(ink_hash2(i + vec2(0.0, 1.0)), ink_hash2(i + vec2(1.0, 1.0)), u.x), u.y);
}

float ink_fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * ink_noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// x = distance to nearest feature point, y = distance to second nearest.
vec2 ink_worley(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(ink_hash2(i + g), ink_hash2(i + g + vec2(17.3, 5.1)));
			float d = length(g + o - f);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return vec2(f1, f2);
}

// Same corner offset in the surface pass and the outline pass, so hulls stay glued to blocks.
vec3 ink_corner_jitter(vec3 local_v, vec3 origin, float amount) {
	vec3 k = origin * 3.17 + sign(local_v) * 1.31;
	return (vec3(ink_hash3(k), ink_hash3(k + vec3(5.2, 1.3, 7.1)), ink_hash3(k + vec3(2.9, 8.4, 3.3))) - 0.5) * amount;
}

// Cel light: a few hard bands instead of a smooth Lambert falloff.
float ink_bands(float e) {
	return smoothstep(0.03, 0.06, e) * 0.42 + smoothstep(0.24, 0.28, e) * 0.33 + smoothstep(0.55, 0.6, e) * 0.25;
}
