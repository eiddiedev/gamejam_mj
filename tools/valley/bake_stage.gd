extends SceneTree
## Rebuild the native, editor-visible static scenes after changing the terrain or landmark generators.
## godot --path . --script res://tools/valley/bake_stage.gd
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Look = preload("res://scripts/valley/ValleyLook.gd")
const Crossings = preload("res://scripts/valley/ValleyCrossings.gd")
const Bones = preload("res://scripts/valley/ValleyBones.gd")
const Ruins = preload("res://scripts/valley/ValleyRuins.gd")
const Keep = preload("res://scripts/valley/ValleyRootKeep.gd")
const BuriedGeometry := preload("res://tools/valley/BuriedGeometry.gd")
const OUTPUT := "res://scenes/valley/groundwork/"

func _initialize() -> void:
	call_deferred("bake")

func bake() -> void:
	# The headless dummy renderer drops the per-instance buffers during serialization.
	if DisplayServer.get_name() == "headless":
		push_error("Bake the static scenes with a native renderer to preserve the vegetation transforms.")
		quit(1)
		return
	var terrain := Relief.new()
	terrain.set_ground_material(Look.terrain_material())
	root.add_child(terrain)
	var cover := Node3D.new()
	root.add_child(cover)
	Look.dress_ground(cover, terrain)
	terrain.ground_material.set_shader_parameter("plant_beds", preload("res://tools/valley/PlantBeds.gd").new().bake(cover))
	var daylight := Node3D.new()
	root.add_child(daylight)
	Look.light_world(daylight)
	var stages := {"ValleyDaylight":daylight, "RiverTerrain":terrain, "RiverCrossings":Crossings.new(), "FallenKing":Bones.new(),
		"WatchRuins":Ruins.new(), "RootKeepAndGroves":Keep.new(), "ValleyUnderstory":cover}
	var burial := BuriedGeometry.new()
	var total_trimmed := Vector2i.ZERO
	for key: String in stages:
		var original: Node3D = stages[key]
		if original.get_parent() == null:
			root.add_child(original)
		if key in ["RiverCrossings","FallenKing","WatchRuins","RootKeepAndGroves"]:
			var trim := burial.trim_stage(original,key)
			total_trimmed += trim
			print(key,": removed ",trim.y," buried triangles from ",trim.x," static meshes")
		var snapshot := Node3D.new()
		snapshot.name = key
		for child in original.get_children():
			copy_into(child,snapshot,snapshot)
		var packed := PackedScene.new()
		var result := packed.pack(snapshot)
		if result == OK:
			result = ResourceSaver.save(packed,OUTPUT+key+".scn",ResourceSaver.FLAG_COMPRESS)
		if result != OK:
			push_error("Could not bake " + key + " ("+error_string(result)+")")
			quit(1)
			return
		print(key,": ",snapshot.find_children("*","",true,false).size()," nodes")
		snapshot.free()
		original.free()
	print("All stages: removed ",total_trimmed.y," buried triangles from ",total_trimmed.x," static meshes")
	quit()

# Flatten procedural ownership, preserving imported meshes, material overrides and real collisions.
# A fresh constructor is important: duplicating the script-driven parent would run its generator again.
func copy_into(source: Node, parent: Node, owner_root: Node) -> void:
	var clone := ClassDB.instantiate(source.get_class()) as Node
	clone.name = source.name
	for property in source.get_property_list():
		var key: StringName = property.name
		if (int(property.usage) & PROPERTY_USAGE_STORAGE) == 0:
			continue
		if key in [&"name",&"script",&"owner",&"scene_file_path",&"unique_name_in_owner",&"multiplayer"]:
			continue
		clone.set(key, source.get(key))
	parent.add_child(clone)
	clone.owner = owner_root
	for child in source.get_children():
		copy_into(child,clone,owner_root)
