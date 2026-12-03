shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// A worn rim catches a moving streak even outside the reach of the lantern.
// Inlay geometry supplies the angular breaks, so both sides read at combat zoom.
instance uniform float blade_heat = 0.;
varying vec3 cast_position;

void vertex() {
	cast_position = VERTEX;
}

void fragment() {
	vec3 alloy = pow(COLOR.rgb, vec3(1.7));
	float radius = length(cast_position.xz);
	float angle = atan(cast_position.z, cast_position.x);
	float lip = smoothstep(0.33, 0.365, radius);
	float streak = smoothstep(0.80, 0.995, cos(angle * 2.0 - TIME * 4.0));
	float highlight = lip * (0.12 + streak * 0.76);
	ALBEDO = alloy;
	METALLIC = 0.36;
	ROUGHNESS = 0.32;
	EMISSION = 0.16 * alloy + vec3(1.0, 0.81, 0.45) * highlight + vec3(0.72, 0.19, 1.45) * blade_heat * lip;
}
