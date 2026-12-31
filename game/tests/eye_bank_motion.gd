extends SceneTree
const Human = preload("res://street/street_human.gd")
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for i in 3:
		await process_frame
	assert(root.gui_get_focus_owner().name == "Street")
	key(true)
	await process_frame
	key(false)
	await scene_changed
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var faces := current_scene.find_children("CharacterHead","Node3D",true,false)
	assert(faces.size()==7)
	var materials := {}
	for face in faces:
		var actor := face.get_parent().get_parent() as Human
		materials[actor._irises[0].material_override.get_instance_id()] = true
		for step in range(-Human.EYE_STEPS,Human.EYE_STEPS+1):
			actor.look_sideways(0,-float(step)/Human.EYE_STEPS*Human.EYE_YAW_LIMIT)
			for eye in 2:
				assert(actor._irises[eye].mesh == actor._iris_meshes[eye*(2*Human.EYE_STEPS+1)+step+Human.EYE_STEPS])
			for closure: float in [0.0, 0.25, 0.91, 0.92, 1.0, 0.42, 0.0]:
				actor._pose_eyelids(closure)
				for node in actor._eye_marks:
					digest.update(var_to_bytes([node.transform,node.visible,node.mesh.get("_surfaces"),node.material_override.albedo_color]))
	assert(materials.size()==7)
	print("EYE_MOTION ",digest.finish().hex_encode())
	quit()
func key(pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_ENTER
	e.physical_keycode = KEY_ENTER
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()
