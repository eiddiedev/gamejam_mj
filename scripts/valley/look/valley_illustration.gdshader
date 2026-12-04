shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
uniform sampler2D surface_normal : hint_normal_roughness_texture, repeat_disable, filter_nearest;
#endif

// The left tile holds the figure and path. The right tile holds their depth.
uniform sampler2D occlusion_plate : repeat_disable, filter_linear;
uniform sampler2D prior_occlusion_plate : repeat_disable, filter_linear;
uniform bool prior_has_blockers = false;
uniform bool next_has_blockers = false;
uniform float reveal_blend = 1.;
uniform vec4 reveal_rect = vec4(0.);
uniform vec2 reveal_eye_depth;
uniform vec3 reveal_feet;
uniform float reveal_span;
uniform vec3 reveal_fixture;

uniform float night_amount : hint_range(0.,1.) = 0.;

#include "res://scripts/valley/look/field/occluder_edge.gdshaderinc"

void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
}

vec3 reveal_from(sampler2D plate, vec2 uv, float view_z, vec3 front, vec3 graphite, float opening, float lip) {
	ivec2 depth_pixel = ivec2((uv+vec2(.5,0.))*vec2(textureSize(plate,0)));
	float rear_z = texelFetch(plate,depth_pixel,0).r;
	float gap = reveal_eye_depth.x - rear_z*reveal_eye_depth.y + view_z;
	// Unselected scenery is present in both views and keeps its original ink.
	float covered = step(.0001,rear_z)*smoothstep(.08,.19,gap);
	vec3 back = sqrt(max(textureLod(plate,uv,0.).rgb,vec3(0.)));
	return mix(front,mix(mix(front,graphite,lip),back,opening),covered);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0/VIEWPORT_SIZE;
	float world_pixel = abs(2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
	float atlas = smoothstep(.14,.32,world_pixel);
	float depth_scale = abs(1.0 / PROJECTION_MATRIX[2][2]);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth_scale *= 2.;
#endif
	float c = textureLod(scene_depth,uv,0.).r;
	vec3 ndc = vec3(uv*2.-1.,c);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ndc.z = c*2.-1.;
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc,1.);
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz/view.w,1.)).xyz;
	// Orthographic metres per pixel and a fixed nib keep the stroke still.
	float pen = clamp(VIEWPORT_SIZE.y / 800., .95, 1.6) * mix(1., .76, atlas);
	vec2 dx = vec2(px.x*pen,0.);
	vec2 dy = vec2(0.,px.y*pen);
	float l = textureLod(scene_depth,uv-dx,0.).r;
	float r = textureLod(scene_depth,uv+dx,0.).r;
	float u = textureLod(scene_depth,uv-dy,0.).r;
	float d = textureLod(scene_depth,uv+dy,0.).r;
	// A ramp has zero second difference. This selects the foreground lip,
	// leaving a long sloped hillside or the plane of a wall unhatched.
	float fold = max(2.*c-l-r, 2.*c-u-d)*depth_scale;
	float silhouette = smoothstep(max(.022,world_pixel*1.6), max(.10,world_pixel*6.5), fold);
	vec2 diagonal = (dx+dy)*1.54;
	float cross_a = textureLod(scene_depth,uv+diagonal,0.).r + textureLod(scene_depth,uv-diagonal,0.).r;
	diagonal.y = -diagonal.y;
	float cross_b = textureLod(scene_depth,uv+diagonal,0.).r + textureLod(scene_depth,uv-diagonal,0.).r;
	float outer = (2.*c-min(cross_a,cross_b))*depth_scale;
	float shoulder = smoothstep(max(.23,world_pixel*9.),max(.58,world_pixel*22.),outer);
	silhouette = max(silhouette,shoulder*mix(.62,.22,atlas));

	vec3 color = textureLod(scene_color,uv,0.).rgb;
	// Work in perceptual values for ink and the packed rear-colour blend.
	// Squaring the result returns the full HDR range to the field tonemapper.
	vec3 pigment = sqrt(max(color, vec3(0.)));
	float ember = smoothstep(.055,.28,pigment.r-pigment.b) * smoothstep(.015,.16,pigment.r-pigment.g);
	ember *= smoothstep(.22,.65,pigment.r);
	// Fade only beyond the 25 m focus plane. A tilted orthographic view
	// needs axial depth here, not the radial distance to the camera origin.
	float distance_haze = smoothstep(26.,43.,-view.z/view.w) * (1.-atlas);
	vec3 air = mix(vec3(.43,.49,.53), vec3(.14,.21,.31), night_amount);
	vec3 wash = mix(pigment, air, distance_haze * .14 * (1.-ember));

	float crease = 0.0;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	vec4 center_surface = textureLod(surface_normal,uv,0.);
	vec4 right_surface = textureLod(surface_normal,uv+dx,0.);
	vec4 upper_surface = textureLod(surface_normal,uv-dy,0.);
	vec3 n = center_surface.rgb*2.-1.;
	vec3 nx = right_surface.rgb*2.-1.;
	vec3 ny = upper_surface.rgb*2.-1.;
	float bend = max(1.-dot(n,nx),1.-dot(n,ny));
	// Only hard changes in the normal deserve an interior stroke. Reject
	// tiny photographic bumps and give the shadow-facing side the extra ink.
	crease = smoothstep(.24,.76,bend)*(.43+.19*max(0.,-n.x))*(1.-atlas*.55);
	// Waxy sprays that overlap other sprays belong to a single painted
	// crown. Keep the outer contour where the adjacent material changes.
	vec3 roughness = vec3(center_surface.a,right_surface.a,upper_surface.a);
	vec3 leaves = 1.-smoothstep(vec3(.04),vec3(.09),abs(roughness-vec3(.4)));
	float leaf_color = smoothstep(.005,.037,pigment.g-min(pigment.r,pigment.b));
	float inside_crown = leaves.x*(.65*min(leaves.y,leaves.z)+.35*max(leaves.y,leaves.z))*leaf_color;
	silhouette *= 1.-.81*inside_crown;
	crease *= 1.-.83*inside_crown;
#endif
	float geom = max(silhouette,crease);
	vec3 graphite = mix(vec3(.028,.044,.057), wash, .24 + atlas*.13);
	vec3 paint = mix(wash, graphite, geom * .77 * (1.-.75*ember));
	if (reveal_rect.z > .0001) {
		vec2 tile = (uv-reveal_rect.xy) / reveal_rect.zw;
		vec2 from_walker = (tile-.5)*reveal_span;
		float radius = length(from_walker);
		float ground_range = length(sightline_on_ground(world,INV_VIEW_MATRIX[2].xyz,reveal_feet.y)-reveal_feet.xz);
		float density = walking_clearance(ground_range,radius);
		density = max(density,reveal_fixture.z*(1.-smoothstep(.60,1.05,distance(from_walker,reveal_fixture.xy))));
		if (density > .0 && all(greaterThan(tile,vec2(.006))) && all(lessThan(tile,vec2(.994)))) {
			float boundary = density-occluder_phase(world);
			float nib_width = clamp(fwidth(boundary),.001,.10);
			vec2 sheet = vec2(dot(world,INV_VIEW_MATRIX[0].xyz),dot(world,INV_VIEW_MATRIX[1].xyz));
			vec2 press = mat2(vec2(.94,.342),vec2(-.342,.94))*sheet*10.5;
			float footprint = max(fwidth(press.x),fwidth(press.y));
			vec2 stagger = press+vec2(.5*mod(floor(press.y),2.),0.);
			float aa = clamp(.45*footprint,.025,.22);
			// Let the gaps between ink dots survive downsampling in smaller windows.
			float ink_radius = mix(.265,.225,smoothstep(.16,.36,footprint));
			float dot_ink = 1.-smoothstep(ink_radius-aa,ink_radius+aa,length(fract(stagger)-.5));
			dot_ink = mix(dot_ink,.22,smoothstep(.48,.72,footprint));
			float opening = smoothstep(-nib_width,nib_width,boundary)*(1.-dot_ink);
			float lip = (1.-smoothstep(0.,nib_width,abs(boundary)))*.62;

			vec3 prior = paint;
			vec3 next = paint;
			vec2 packed_uv = tile*vec2(.5,1.);
			if (prior_has_blockers && reveal_blend < 1.)
				prior = reveal_from(prior_occlusion_plate,packed_uv,view.z/view.w,paint,graphite,opening,lip);
			if (next_has_blockers && reveal_blend > 0.)
				next = reveal_from(occlusion_plate,packed_uv,view.z/view.w,paint,graphite,opening,lip);
			paint = mix(prior,next,reveal_blend);
		}
	}
	vec2 frame = uv*2.-1.;
	float edge = smoothstep(.30, 1.8, dot(frame,frame));
	ALBEDO = paint*paint * (1. - edge*mix(.095,.23,night_amount)*(1.-atlas));
}
