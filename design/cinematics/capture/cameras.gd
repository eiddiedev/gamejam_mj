extends SceneTree
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
var screen:SubViewport
var stage:Node3D
var cam:Camera3D
var sun:DirectionalLight3D
var rig:Node3D
var gate:Vector3
var line:Vector3
var inward:Vector3
var projection:ImageTexture
func _initialize(): main.call_deferred()
func ground(xz:Vector2)->Vector3:return Vector3(xz.x,Relief.height_at(xz),xz.y)
func gatepos(a:float)->Vector3:
	var radius=Vector2(141,108)*(1.+.019*sin(a*3.+.6)+.008*cos(a*7.))
	return ground(Layout.pixels_to_world(Vector2(1091,663)+Vector2(cos(a),sin(a))*radius))
func clear_canopy():
	# The trail passes below overhanging canopy. Remove the few boughs occluding the overhead lens.
	for group in stage.find_children("*","MultiMeshInstance3D",true,false):
		var mesh:MultiMesh=group.multimesh
		if not mesh or not mesh.mesh:continue
		var n=String(group.get_path()).to_lower()
		if not (mesh.mesh.get_aabb().size.y>1.6 or "canop" in n or "grove" in n or "crown" in n or "tree" in n):continue
		var adjust=false
		for j in mesh.instance_count:
			var tr=mesh.get_instance_transform(j)
			var pp=group.to_global(tr.origin)
			if pp.x < -161 and pp.x>-199 and pp.z>45 and pp.z<112:
				if not adjust:
					mesh=mesh.duplicate()
					group.multimesh=mesh
					adjust=true
				tr.origin.y-=150
				mesh.set_instance_transform(j,tr)
func aim(pos:Vector3,focus:Vector3,fov:float):
	cam.fov=fov
	cam.global_position=pos
	cam.look_at(focus)
func frame(shot:String,t:float,mode:int):
	var k=t*t*(3.-2.*t)
	match shot:
		"king":
			var pick=2 if mode<0 else mode
			var target=Vector3(-166,7.1,76.8)+Vector3(.28,0,-.36)*k
			var ofs=[Vector3(-5,60,13),Vector3(-10,60,-7),Vector3(-17,58,7),Vector3(-13,56,3),Vector3(-8,57,-10),Vector3(6,59,-12)][pick]
			aim(target+ofs+Vector3(.36,.84,-.3)*k,target,45.5)
		"gate":
			var pick=1 if mode<0 else mode
			var side=[-3.4,-1.5,0.,1.9,3.,4.5][pick]
			var target=gate+Vector3.UP*1.59+line*(.04+.16*k)
			var pos=gate+line*(side+.28*k)-inward*(5.85-.31*k)
			pos.y=gate.y+1.44+.06*k
			aim(pos,target,48)

func create_pattern():
	var n=FastNoiseLite.new()
	n.seed=771
	n.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency=.004
	n.fractal_octaves=3
	var im=Image.create_empty(384,384,false,Image.FORMAT_RGB8)
	for y in 384:
		for x in 384:
			var uv=(Vector2(x,y)/383.-Vector2(.5,.50))*2.
			var body=exp(-.75*(uv.x*uv.x+uv.y*uv.y))
			var cloud=n.get_noise_2d(x,y)
			var fine=n.get_noise_2d(x*3.6+337,y*3.6+247)
			var v=clampf((.55+cloud*.55+fine*.15)*body+.13,0.,1.)
			im.set_pixel(x,y,Color(v,v,v))
	im.generate_mipmaps()
	projection=ImageTexture.create_from_image(im)
func shaft(title:String,position:Vector3,aim_at:Vector3,color:Color,energy:float,reach:float,angle:float)->SpotLight3D:
	var s=SpotLight3D.new()
	s.name=title
	rig.add_child(s)
	s.global_position=position
	s.look_at(aim_at)
	s.spot_range=reach
	s.spot_angle=angle
	s.spot_angle_attenuation=.83
	s.spot_attenuation=.35
	s.shadow_enabled=true
	s.shadow_bias=.025
	s.shadow_normal_bias=.53
	s.light_color=color
	s.light_energy=energy
	s.light_projector=projection
	return s
func canyon_sky()->Sky:
	var shader=Shader.new()
	shader.code="""shader_type sky;
	float hash21(vec2 p) {p=fract(p*vec2(.1031,.11369));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x);}
	float valley_noise(vec2 p){vec2 i=floor(p);vec2 t=fract(p);t=t*t*(3.-2.*t);return mix(mix(hash21(i),hash21(i+vec2(1,0)),t.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1)),t.x),t.y);}
	float cloud(vec2 p){float f=.0;float gain=.54;for(int i=0;i<4;i++){f+=gain*valley_noise(p);p=mat2(vec2(1.89,.47),vec2(-.41,1.91))*p+vec2(7.8,9.4); gain*=.48;}return f;}
	void sky(){
	vec3 d=EYEDIR;float y=clamp(d.y,-.05,1.);
	vec2 uv=d.xz/(max(y,.009)+.20);
	float patches=cloud(uv*vec2(.85,1.28)+vec2(3.25,-3.7));
	float sheets=cloud(uv*vec2(1.9,2.4)+vec2(14.2,-.6));
	float bank=smoothstep(.23,.72,.75*patches+.26*sheets+.08*y);
	vec3 grad=mix(vec3(.51,.50,.465),vec3(.119,.174,.226),smoothstep(-.03,.77,y));
	float low=pow(clamp(1.-abs(y-.09)*3.,0.,1.),3.);
	float open=pow(clamp((1.-patches)*1.41,0.,1.),3.);
	grad+=open*low*vec3(.115,.088,.05);
	vec3 vapor=mix(vec3(.235,.26,.289),vec3(.087,.111,.145),smoothstep(.01,.56,y));
	COLOR=mix(grad,vapor,bank*.84)*.78;
	}
	"""
	var material=ShaderMaterial.new();material.shader=shader
	var sky=Sky.new();sky.sky_material=material
	return sky
func set_lighting(shot:String,index:int):
	if is_instance_valid(rig):rig.free()
	rig=Node3D.new()
	stage.add_child(rig)
	sun=DirectionalLight3D.new()
	rig.add_child(sun)
	sun.shadow_enabled=true
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance=160
	sun.shadow_bias=.025
	sun.shadow_normal_bias=.85
	sun.light_angular_distance=.7
	var env=Environment.new()
	cam.environment=env
	env.background_mode=Environment.BG_SKY
	var sky:=Sky.new()
	var sky_mat=ProceduralSkyMaterial.new()
	sky_mat.sky_top_color=Color("#3d526a")
	sky_mat.sky_horizon_color=Color("#a1a4a0")
	sky_mat.sky_curve=.19
	sky_mat.ground_horizon_color=Color("#858e90")
	sky_mat.ground_bottom_color=Color("#494c57")
	sky_mat.sun_angle_max=.65
	sky.sky_material=sky_mat
	env.sky=canyon_sky()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#afc2d9")
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy=[.22,.255,.31,.287][index]
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=1.035
	env.tonemap_white=5.
	env.ssao_enabled=true
	env.ssao_radius=1.35 if shot=="king" else .72
	env.ssao_intensity=2.4 if shot=="king" else 1.65
	env.ssao_power=1.35
	env.ssao_ao_channel_affect=.6
	env.fog_enabled=true
	env.fog_mode=Environment.FOG_MODE_DEPTH
	env.fog_light_color=Color("#8a98a5")
	env.fog_light_energy=.80
	env.fog_sky_affect=.15
	env.fog_depth_begin=51. if shot=="king" else 9.
	env.fog_depth_end=420. if shot=="king" else 111.
	env.fog_depth_curve=1.4 if shot=="king" else .81
	if shot=="king":
		var tar=Vector3(-165,6.4,72)
		sun.rotation_degrees=Vector3([-16.,-23.,-21.,-14.][index],[43.,125.,-152.,-83.][index],0)
		sun.light_color=Color("#d9d7cf")
		sun.light_energy=[.48,.49,.54,.53][index]
		var off=[Vector3(18,27,-34),Vector3(-31,20,-29),Vector3(38,26,18),Vector3(-24,23,36)][index]
		shaft("Last sun along the ribs",tar+off,tar,Color("#ffdfa7"),[4.2,5.4,5.0,5.3][index],100.,29.)
		var metal=grip_position()
		shaft("Late edge on the pommel",metal+Vector3(-7.5,10,-12),metal,Color("#e4d5bd"),1.85,32.,25.)
		var shoulder=Vector3(-153,9.,75.)
		var bs=shaft("Low scrape across the upper ribs",shoulder+Vector3(18,14,-11),shoulder,Color("#eadcc5"),[2.8,3.3,4.0,5.3][index],47.,27.)
		bs.light_projector=null
		bs.spot_angle_attenuation=1.65
		var back=Vector3(-149,10,62)
		shaft("Sky on the crown",back+Vector3(-14,12,-19),back,Color("#cbdcec"),2.39,48.,27.)
	else:
		env.fog_depth_begin=12.
		env.fog_depth_end=180.
		env.fog_depth_curve=1.045
		var target=gate+Vector3.UP*1.76
		sun.rotation_degrees=Vector3([-15.,-20.,-26.,-13.][index],[42.,112.,-87.,-14.][index],0.)
		sun.light_color=Color("#ecdbbd")
		sun.light_energy=[.69,.65,.59,.67][index]
		var side=[-8.2,7.9,-7.4,8.2][index]
		var loc=gate + line*side -inward*[2.6,3.0,4.1,.6][index]+Vector3.UP*[5.5,6.2,4.2,4.9][index]
		shaft("Light catching the outer jamb",loc,target,Color("#ffdfb6"),[3.15,3.45,3.5,3.8][index],24.,28.)
		shaft("Rim in the far ward",gate+inward*14.-line*4.+Vector3.UP*9.,gate+inward*13.,Color("#edd8b5"),2.1,31.,38.)
		var crown=target+Vector3.UP*.58-line*.48
		var mould=shaft("Late grazing light along the cut arch",crown+line*5.9-inward*.58+Vector3.UP*2.25,crown,Color("#ead4af"),[3.42,1.1,1.15,3.86][index],12.,25.)
		mould.spot_angle_attenuation=1.2
		mould.light_projector=null
		var r=shaft("Courtyard sky contour",gate+inward*3.1-line*2.3+Vector3.UP*5.3,target,Color("#b5c8de"),.72,13.,33.)
		var focus=CameraAttributesPractical.new()
		focus.dof_blur_far_enabled=true
		focus.dof_blur_far_distance=26.
		focus.dof_blur_far_transition=45.
		focus.dof_blur_amount=.061
		cam.attributes=focus
func grip_position()->Vector3:
	return Vector3(-167.98,8.27,57.33)
func main():
	var proof=OS.get_environment("PROOF")=="1"
	var out=OS.get_environment("CINE_OUT")
	root.unfocusable=true
	root.size=Vector2i(32,32)
	screen=SubViewport.new()
	screen.size=Vector2i(960,600) if proof else Vector2i(1920,1200)
	screen.own_world_3d=true
	screen.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	screen.msaa_3d=Viewport.MSAA_2X
	root.add_child(screen)
	stage=Node3D.new()
	screen.add_child(stage)
	for sc in ["RiverTerrain","RiverCrossings","FallenKing","WatchRuins","RootKeepAndGroves","ValleyUnderstory"]:
		stage.add_child(load("res://scenes/valley/groundwork/"+sc+".scn").instantiate())
	clear_canopy()
	cam=Camera3D.new()
	stage.add_child(cam)
	cam.near=.07
	cam.far=610
	cam.make_current()
	var angle=118.5*TAU/132.
	gate=gatepos(angle)
	line=gatepos(angle+.006)-gatepos(angle-.006)
	line.y=0
	line=line.normalized()
	inward=Vector3(-line.z,0,line.x)
	create_pattern()
	for shot in ["king","gate"]:
		var take=[0,1,2,3] if proof else [int(OS.get_environment(shot.to_upper()+"_LIGHT"))]
		for idx in take:
			set_lighting(shot,idx)
			var length=1 if proof else (100 if shot=="king" else 148)
			for i in length:
				var t=.45 if proof else float(i)/215.
				frame(shot,t,-1)
				if i==0:
					for wait in 3:
						await process_frame
						RenderingServer.force_draw(false,1./24.)
				await process_frame
				RenderingServer.force_draw(false,1./24.)
				var num=idx if proof else i
				screen.get_texture().get_image().save_jpg(out.path_join(shot+"-%03d.jpg"%num),.96)
				if i%24==0:print(shot," rig ",idx," frame ",i)
	quit()
