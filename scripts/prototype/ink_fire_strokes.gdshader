shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://scripts/prototype/ink_common.gdshaderinc"

// Subtle radial ink strokes near the bonfire embers.
uniform vec4 color : source_color = vec4(0.45, 0.16, 0.05, 1.0);
uniform float spokes = 72.0;

void fragment() {
	float boil = floor(TIME * 4.0);
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float s = (ang / 6.28318 + 0.5) * spokes;
	float id = floor(s);
	float f = fract(s);
	float h = ink_hash2(vec2(id, floor(boil * 0.5)));
	float r0 = 0.28 + 0.18 * h;
	float r1 = r0 + 0.06 + 0.16 * ink_hash2(vec2(id + 3.0, 1.0));
	float exists = step(0.52, ink_hash2(vec2(id + 11.0, 2.0)));
	float taper = smoothstep(r0, r0 + 0.03, r) * smoothstep(r1, r1 - 0.06, r);
	float thick = 0.14 * taper / max(r, 0.12) * 0.5;
	float a = exists * (1.0 - smoothstep(thick * 0.55, thick, abs(f - 0.5)));
	if (a < 0.01) {
		discard;
	}
	ALBEDO = color.rgb;
	ALPHA = a * 0.55;
}
