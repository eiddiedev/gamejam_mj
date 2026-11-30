float valley_hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx)*vec3(.1031,.1030,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

// A continuous field avoids a whole screen-sized leaf cell switching in one
// frame. It is tied to the canopy in world space, independent of frame rate.
float canopy_grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f *= f*(3.-2.*f);
	return mix(mix(valley_hash(cell),valley_hash(cell+vec2(1.,0.)),f.x),
		mix(valley_hash(cell+vec2(0.,1.)),valley_hash(cell+1.),f.x),f.y);
}

float occluder_phase(vec3 world) {
	vec2 pos = world.xz + world.y*vec2(.54,-.67);
	return .64*canopy_grain(pos*2.94) + .36*canopy_grain(pos*6.27+vec2(2.4));
}

vec2 sightline_on_ground(vec3 world, vec3 eye, float ground_y) {
	return world.xz-eye.xz*((world.y-ground_y)/eye.y);
}

const float CLEAR_RADIUS = 1.05;

float walking_clearance(float ground_distance, float screen_distance) {
	// Keep the full body and its footing clear, including the uphill side
	// of the original ground-projected opening.
	return max(1.-smoothstep(1.3,2.7,ground_distance),
			1.-smoothstep(CLEAR_RADIUS,1.34,screen_distance));
}
