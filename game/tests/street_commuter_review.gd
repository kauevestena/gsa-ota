extends "res://tests/street_cast_review.gd"
## Approach the east sidewalk from the ordinary title and walking camera.

const COMMUTER_ROUTE := [[KEY_D, 617], [KEY_W, 90], [0, 140]]
const VEST_ROUTE := [[KEY_D, 583], [KEY_W, 90], [0, 175]]


func _run() -> void:
	var quilted := "--quilted-vest" in OS.get_cmdline_user_args()
	var label := "quilted-vest" if quilted else "commuter"
	if not _capture_dir.is_empty() and DisplayServer.get_name() == "headless":
		_fail("East-side capture requires a graphical display")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var resident: Node3D = current_scene.get_node("Pedestrians").get_child(4 if quilted else 1)
	var model: Node3D = resident.get_node("StreetHuman")
	var camera := root.get_camera_3d()
	if model.outfit_id != ("quilted vest" if quilted else "crossbody commuter"):
		_fail("The east sidewalk no longer has the authored " + label)
		return
	var jog_ticks := 0
	var visible_ticks := 0
	var maximum_height := 0.0
	var previous_passage := 0.0
	var captures := 0
	for leg in (VEST_ROUTE if quilted else COMMUTER_ROUTE):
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
			if captures >= 2 or (captures > 0 and absf(resident.global_position.z - previous_passage) < 0.48):
				continue
			previous_passage = resident.global_position.z
			captures += 1
			if not _capture_dir.is_empty():
				await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image()
				if shot == null or shot.is_empty() or shot.save_png(_capture_dir.path_join(
						"street-%s-passing-%d.png" % [label, captures])) != OK:
					_fail("Could not capture the ordinary " + label + " pass")
					return
		if key != 0:
			_key(key, false)
	if visible_ticks < 30 or captures != 2:
		_fail("Too little visible east-side %s movement: %d ticks, %d poses" % [label, visible_ticks, captures])
		return
	print("%s visible for %d ticks, up to %.1f pixels tall at 540p" % [label, visible_ticks, maximum_height])
	print("GSA_OTA_LIVE_QUILTED_VEST_PASS" if quilted else "GSA_OTA_LIVE_COMMUTER_PASS")
	quit()
