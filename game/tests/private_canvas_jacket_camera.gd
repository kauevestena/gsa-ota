extends "res://tests/street_cast_motion.gd"
const ROUTE := [[KEY_D, 59], [KEY_W, 241], [0, 96], [KEY_A, 143], [KEY_W, 274]]
var _seen := {}
var _last := {}
var _output := OS.get_environment("GSA_OTA_CANVAS_PICS")


func _run() -> void:
	root.size = Vector2i(960, 540)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var street := current_scene
	var walker: CharacterBody3D = street.get_node("Walker")
	var jacket: Node3D = street.get_node("Pedestrians").get_child(0)
	var model: Node3D = jacket.get_node("StreetHuman")
	if model.outfit_id != "work jacket":
		_fail("Unexpected resident")
		return
	var camera := root.get_camera_3d()
	var light_axis := Vector3.ZERO
	for light: DirectionalLight3D in street.find_children("*", "DirectionalLight3D", false, false):
		if light.shadow_enabled:
			light_axis = light.global_basis.z.normalized()
			if OS.get_environment("GSA_OTA_CANVAS_LIGHTING") == "low":
				light.light_energy *= 0.26
			break
	var tick := 0
	for leg in ROUTE:
		var key: Key = leg[0]
		if key != 0:
			_key(key, true)
		for step in leg[1]:
			await physics_frame
			tick += 1
			# Read physics only before the one possible render await in
			# this tick. The next walk tick may sample the other outfit.
			if key != 0 and (key == KEY_A or tick <= 55 or tick >= 615):
				if await _one("surveyor", tick, walker, walker._avatar, walker, camera, light_axis):
					continue
			var height := _natural_height(walker, camera, model)
			if height >= 75.0 and height <= 125.0:
				await _one("jacket", tick, jacket, model, walker, camera, light_axis)
		if key != 0:
			_key(key, false)
	print("GSA_OTA_CANVAS_CAMERA_PASS ", _seen)
	if int(_seen.get("surveyor_sun", 0)) + int(_seen.get("surveyor_shade", 0)) < 4 \
			or int(_seen.get("jacket_sun", 0)) + int(_seen.get("jacket_shade", 0)) < 4:
		_fail("Need four readable motion frames per outfit")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	quit()


func _one(label: String, tick: int, actor: Node3D, human: Node3D,
		walker: CharacterBody3D, camera: Camera3D, light_axis: Vector3) -> bool:
	var rig: Skeleton3D = human._arm_rigs[0]
	var at := human.to_global(Vector3(0.0, 1.35, 0.0))
	var screen := camera.unproject_position(at)
	if not root.get_visible_rect().grow(-25).has_point(screen):
		return false
	var space := walker.get_world_3d().direct_space_state
	var exclude: Array[RID] = [walker.get_rid()]
	if actor is CollisionObject3D and actor != walker:
		exclude.append(actor.get_rid())
	var sunlight := PhysicsRayQueryParameters3D.create(at, at + light_axis * 70.0, 1, exclude)
	var bucket := label + ("_sun" if space.intersect_ray(sunlight).is_empty() else "_shade")
	var count: int = _seen.get(bucket, 0)
	if count >= 4 or tick - int(_last.get(bucket, -100)) < 14:
		return false
	_seen[bucket] = count + 1
	_last[bucket] = tick
	var filename := "%s_%03d.png" % [bucket, tick]
	print("GSA_OTA_CANVAS_FRAME ", filename, " ", [screen, actor.global_transform, camera.global_transform, rig.get_bone_pose(1)])
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img.get_size() != Vector2i(960, 540) or img.save_png(_output.path_join(filename)) != OK:
			_fail("Unable to capture matched game frame")
	return true
