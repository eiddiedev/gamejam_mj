extends SceneTree

func _initialize() -> void:
	capture.call_deferred()

func simulate_key(code:Key, down:bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode=code
	key.keycode=code
	key.pressed=down
	Input.parse_input_event(key)
	Input.flush_buffered_events()

func capture() -> void:
	var dest:String=OS.get_environment("CAPTURE_FRAMES")
	var profile:String=OS.get_environment("NIGHTWATCH_PROFILE")
	assert(not profile.is_empty() and not dest.is_empty())
	var file:=FileAccess.open(profile,FileAccess.WRITE)
	file.store_var({"version":3,"journal":{"oath":true},"seed_value":34128})
	file.close()
	root.unfocusable=true
	root.size=Vector2i(32,32)
	var screen:=SubViewport.new()
	screen.size=Vector2i(1920,1200)
	screen.size_2d_override=Vector2i(1280,800)
	screen.size_2d_override_stretch=true
	screen.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	screen.own_world_3d=true
	root.add_child(screen)
	var world=load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	print("LOADED_WORLD")
	screen.add_child(world)
	print("ADDED_WORLD")
	for sig in [root.focus_exited,root.focus_entered]:
		for row in sig.get_connections():
			if row.callable.get_object()==world:
				sig.disconnect(row.callable)
	world.set_foreground(true)
	screen.scaling_3d_scale=.84
	world.hud.visible=false
	var hidden_layers: Dictionary={}
	for label in world.find_children("*","Label3D",true,false):
		hidden_layers[label]=label.layers
		label.layers=0
	for icon in world.find_children("*","Sprite3D",true,false):
		if icon.name in ["SalvageMark","RuinMark"]:
			hidden_layers[icon]=icon.layers
			icon.layers=0
	world.trail_guide.hide()
	print("Hidden 3D labels and markers ",hidden_layers.size())
	screen.disable_3d=false
	Engine.max_fps=0
	for i in range(3):
		await process_frame
		RenderingServer.force_draw(false,1.0/24.0)
	for i in range(168):
		if not world.foreground or screen.disable_3d:
			world.set_foreground(true)
			screen.disable_3d=false
		if i==134:
			for node in hidden_layers:
				node.layers=hidden_layers[node]
			world.trail_guide.show()
			world.hud.visible=true
			simulate_key(KEY_RIGHT,true)
		if i==163:
			simulate_key(KEY_RIGHT,false)
		await process_frame
		RenderingServer.force_draw(false,1.0/24.0)
		var pic:=screen.get_texture().get_image()
		if not pic or pic.is_empty():
			print("CAPTURE_EMPTY ",i)
			quit(2)
			return
		var err=pic.save_jpg(dest.path_join("frame-%03d.jpg"%i),.96)
		if err!=OK:
			print("CAPTURE_WRITE_FAILED ",i,err)
			quit(3)
			return
		if i%12==0: print("CAPTURE ",i," pose ",world.walker.global_position," framebuffer ",pic.get_size()," key=",Input.is_key_pressed(KEY_RIGHT))
	print("CAPTURE COMPLETE")
	quit()
