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

#include "res://scripts/valley/look/field/occluder_edge.gdshaderinc"
const vec3 LUMA = vec3(.25,.60,.15);

void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
}

vec3 wash_palette(float value) {
	// Values are in a perceptual space. Shadows use indigo and fir; broad
	// stone planes turn to cool sage and then a desaturated chalk.
	vec3 dark = vec3(.047,.090,.108);
	vec3 fir = vec3(.205,.278,.279);
	vec3 sage = vec3(.381,.449,.398);
	vec3 chalk = vec3(.716,.759,.689);
	vec3 under = mix(dark,fir,smoothstep(.0,.33,value));
	vec3 middle = mix(under,sage,smoothstep(.24,.61,value));
	return mix(middle,chalk,smoothstep(.49,1.04,value)) + max(value-1.0,0.0)*.36;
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
	vec2 paper_pos = world.xz+world.yy*vec2(.32,.67);
	float tick = floor(TIME*6.);
	float stroke = sin(dot(paper_pos,vec2(5.9,2.7))+.44*sin(paper_pos.y*11.));
	float twitch = valley_hash(floor(paper_pos*2.)+vec2(tick,-tick))-.5;
	float press = clamp(VIEWPORT_SIZE.y / 770.,.94,1.62);
	// The plate stays registered; only the tip pressure changes for each
	// held six-frame-per-second drawing. Large foreground forms carry a
	// fine, soft shoulder around the stronger center of the line.
	float pen = press * mix(1.1,.72,atlas) * (1.+.12*stroke+.12*twitch);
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
	vec3 sum = color*1.65;
	float total = 1.65;
	// Smooth scanned grit in a single pass. At an occlusion boundary only
	// taps on the same plane contribute, so pale stone never bleeds into sky.
	vec2 taps[4] = { -dx,dx,-dy,dy };
	float zs[4] = { l,r,u,d };
	for(int i=0;i<4;i++){
		float w = 1.-smoothstep(.045, max(.14,world_pixel*6.), abs(c-zs[i])*depth_scale);
		sum += textureLod(scene_color,uv+taps[i],0.).rgb*w;
		total += w;
	}
	vec3 pigment = sqrt(max(mix(color, sum/total,.32),vec3(0.)));
	float value = dot(pigment,LUMA);
	float ember = smoothstep(.045,.23,pigment.r-pigment.b) * smoothstep(.008,.105,pigment.r-pigment.g);
	ember *= smoothstep(.13,.42,pigment.r);
	float step_size = .085;
	float block = (floor(value/step_size)+smoothstep(.22,.78,fract(value/step_size)))*step_size;
	float v = mix(value,block,.55);
	// Tint the value of the drawing, leaving the pigment differences between
	// leaf, bark and stone intact even when they receive the same illumination.
	vec3 palette = wash_palette(v);
	float ink_value = mix(v, dot(palette,LUMA), .26);
	vec3 wash = vec3(ink_value) + (pigment-vec3(value))*1.12;
	wash += (palette-vec3(dot(palette,LUMA))) * mix(.16,.08,atlas);
	// Along the oblique field camera, distant walls recede into blue slate,
	// while vegetation below the camera keeps the greener underlying pigment.
	float distance_wash = smoothstep(-2.,13.,-view.z/view.w - 25.) * (1.-atlas);
	wash = mix(wash, wash*vec3(.86,.98,1.09)+vec3(.001,.005,.015),distance_wash*.79);
	wash = mix(wash,pigment,ember*.85);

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
	float nib = valley_hash(floor(paper_pos*34.));
	float skip = valley_hash(floor(paper_pos*16.)+vec2(tick, -tick));
	float pressure = .88+.12*nib-.105*step(.90,skip);
	vec3 graphite = mix(vec3(.022,.038,.046),wash,.095 + atlas*.13);
	// The reflected light may show through an edge caught by the fire.
	vec3 paint = mix(wash,graphite,geom*pressure*(1.-.30*ember));
	paint *= 1.0 + (nib-.5)*.025;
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
			float dot_ink = 1.-smoothstep(.265-aa,.265+aa,length(fract(stagger)-.5));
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
	ALBEDO = paint*paint;
}
