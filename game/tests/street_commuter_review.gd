extends "res://tests/street_cast_review.gd"
## Approach the east sidewalk from the ordinary title and walking camera.

const Human = preload("res://street/street_human.gd")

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
	var support_samples := 0
	var widest_support_bend := 0.0
	var vest_head_roll2 := 0.0
	var vest_chest_roll2 := 0.0
	var strap_gaze_ticks := 0
	var max_strap_pitch := 0.0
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
			if quilted:
				var support := _quilted_support_angle(resident, model)
				if support < 0.0:
					_fail("Quilted-vest step left its original shoe target")
					return
				if support > 0.0:
					support_samples += 1
					widest_support_bend = maxf(widest_support_bend, support)
					var head_roll := asin(clampf(model._head_pivot.global_basis.x.normalized().y, -1.0, 1.0))
					var chest_roll := asin(clampf(model._body.global_basis.x.normalized().y, -1.0, 1.0))
					vest_head_roll2 += head_roll * head_roll
					vest_chest_roll2 += chest_roll * chest_roll
			if not quilted and absf(model._body.rotation.x) > 0.062:
				strap_gaze_ticks += 1
				var gaze: Vector3 = -model._head_pivot.global_basis.z.normalized()
				max_strap_pitch = maxf(max_strap_pitch, absf(asin(clampf(gaze.y, -1.0, 1.0))))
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
	if quilted:
		if support_samples < 8 or widest_support_bend > 32.0:
			_fail("Quilted-vest mid-support stayed crouched: %.2f° over %d live samples" %
				[widest_support_bend, support_samples])
			return
		print("GSA_OTA_QUILTED_UPRIGHT_SUPPORT_PASS %.2f° over %d live samples" %
			[widest_support_bend, support_samples])
		var ratio := sqrt(vest_head_roll2 / maxf(1e-9, vest_chest_roll2))
		if vest_chest_roll2 < 0.001 or ratio < 0.10 or ratio > 0.65:
			_fail("The quilted resident should keep a little head sway, not copy the shoulders: %.3f" % ratio)
			return
		print("GSA_OTA_QUILTED_CRUISE_GAZE_PASS")
	else:
		if strap_gaze_ticks < 12 or max_strap_pitch > deg_to_rad(2.6):
			_fail("Commuter looked down with the loaded strap: %.2f° over %d visible steps" %
				[rad_to_deg(max_strap_pitch), strap_gaze_ticks])
			return
		print("GSA_OTA_COMMUTER_STRAP_GAZE_PASS")
	print("%s visible for %d ticks, up to %.1f pixels tall at 540p" % [label, visible_ticks, maximum_height])
	print("GSA_OTA_LIVE_QUILTED_VEST_PASS" if quilted else "GSA_OTA_LIVE_COMMUTER_PASS")
	quit()


func _quilted_support_angle(resident: Node3D, model: Node3D) -> float:
	# Confirm a moving, loaded foot, not the bent knee swinging past it.
	var time := fposmod(resident._elapsed, resident._cycle)
	var leg = resident._legs[resident._active_leg(time)]
	var leg_time: float = time - leg.starts_at
	if minf(leg_time, leg.travel_time - leg_time) < leg.ease_time or resident._yield_rate < 0.99:
		return 0.0
	var distance: float = resident._distance_at_time(leg, leg_time)
	var route: Vector3 = model.route_gait(distance, leg.length)
	for side in 2:
		var support := fposmod(route.x + 0.5 * side, 1.0)
		if support < 0.23 or support > 0.33:
			continue
		var ankle: Node3D = model._ankles[side]
		var target: Transform3D = model._route_shoe_target(side, route.x, distance / model.scale.x, route.y, route.z)
		if ankle.global_position.distance_to(target.origin) > 0.00002:
			return -1.0
		return rad_to_deg(absf(model._knees[side].rotation.x))
	return 0.0
