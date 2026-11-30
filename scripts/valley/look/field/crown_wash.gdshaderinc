// Pigments shared by near sprays and the distant, azimuth-matched crown.
uniform vec4 oak_shade : source_color = vec4(.22,.34,.24,1.);
uniform vec4 oak_green : source_color = vec4(.42,.54,.32,1.);
uniform vec4 oak_sun : source_color = vec4(.66,.70,.44,1.);

vec3 crown_pigment(vec3 sample_color) {
	vec3 ink = sqrt(max(sample_color,vec3(0.0)));
	float lightness = dot(ink,vec3(.20,.61,.19));
	float wet = smoothstep(.12,.41,lightness);
	float exposed = smoothstep(.36,.65,lightness);
	vec3 woodland = mix(mix(oak_shade.rgb,oak_green.rgb,wet),oak_sun.rgb,exposed*.85);
	float pigment = smoothstep(-.03,.075,ink.g-ink.r)*smoothstep(.005,.13,ink.g-ink.b);
	return mix(sample_color,woodland,.86*pigment);
}
