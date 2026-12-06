extends "res://tests/street_cast_review.gd"
## Unmodified title, walker, commuter and perspective camera on the east sidewalk.

const ROUTE := [[KEY_D, 617], [KEY_W, 90], [0, 140]]


func _run() -> void:
	if not _capture_dir.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Commuter capture requires a graphical display")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var commuter: Node3D = current_scene.get_node("Pedestrians").get_child(1)
	var model: Node3D = commuter.get_node("StreetHuman")
	var camera := root.get_camera_3d()
	if model.outfit_id != "crossbody commuter":
		_fail("The east sidewalk no longer has the authored commuter")
		return
	var jog_ticks := 0
	var visible_ticks := 0
	var maximum_height := 0.0
	var previous_passage := 0.0
	var captures := 0
	for leg in ROUTE:
		var key: Key = leg[0]
		if key != 0:
			_key(key, true)
		for tick in leg[1]:
			await physics_frame
			jog_ticks += 1
			if jog_ticks < 770:
				continue
			var feet := model.to_global(Vector3.UP * 0.04)
			var head := model.to_global(Vector3.UP * 1.72)
			var depth := -(camera.global_transform.affine_inverse() * feet).z
			if camera != root.get_camera_3d() or not walker.is_on_floor() or \
				depth < 2.0 or depth > 8.0 or not _readable(walker, camera, feet, head, depth):
				continue
			var height := _height(camera, feet, head)
			if height < 115.0 or height > 156.0:
				continue
			visible_ticks += 1
			maximum_height = maxf(maximum_height, height)
			if captures >= 2 or (captures > 0 and absf(commuter.global_position.z - previous_passage) < 0.48):
				continue
			previous_passage = commuter.global_position.z
			captures += 1
			if not _capture_dir.is_empty():
				await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image()
				if shot == null or shot.is_empty() or shot.save_png(_capture_dir.path_join(
						"street-commuter-passing-%d.png" % captures)) != OK:
					_fail("Could not capture the ordinary commuter pass")
					return
		if key != 0:
			_key(key, false)
	if visible_ticks < 30 or captures != 2:
		_fail("Too little visible east-side commuter movement: %d ticks, %d poses" % [visible_ticks, captures])
		return
	print("Commuter visible for %d ticks, up to %.1f pixels tall at 540p" % [visible_ticks, maximum_height])
	print("GSA_OTA_LIVE_COMMUTER_PASS")
	quit()
