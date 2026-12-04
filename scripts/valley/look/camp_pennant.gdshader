shader_type spatial;
render_mode cull_disabled;

uniform vec4 cloth_color : source_color;
varying float fold;

void vertex() {
	float fly = UV.x;
	float phase = dot(MODEL_MATRIX[3].xz, vec2(0.53, 0.31)) - TIME * 3.2;
	float wave = phase + fly * 7.4 + UV.y * 0.7;
	fold = sin(wave);
	VERTEX.z += fly * (0.17 * fold + 0.035 * sin(wave * 2.0));
	VERTEX.y += fly * (-0.09 + 0.045 * sin(wave + 0.8));
	// Cut a shallow swallowtail into the unsupported edge.
	VERTEX.x -= smoothstep(0.6, 1.0, fly) * 0.22 * (1.0 - abs(2.0 * UV.y - 1.0));
}

void fragment() {
	float hem = step(min(UV.y, 1.0 - UV.y), 0.045);
	ALBEDO = cloth_color.rgb * (0.92 + 0.16 * fold + 0.24 * hem);
	ROUGHNESS = 1.0;
}
