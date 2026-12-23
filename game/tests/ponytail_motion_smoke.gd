extends SceneTree
## Measure original secondary hair motion through the production walking camera.
const Pedestrian = preload("res://street/pedestrian.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var camera := root.get_camera_3d()
	var resident: Pedestrian = current_scene.get_node("Pedestrians").get_child(4)
	var model := resident._avatar
	var crown := model._head_pivot.get_node("Headwear") as Node3D
	var tail := crown.get_node_or_null("PonytailSwing") as Node3D
	if tail == null:
		push_error("The tied hair moves as a rigid part of the head")
		quit(1)
		return
	walker.global_position = Vector3(resident.start.x - 1.2, 0.95, 20.5)
	var capture := OS.get_environment("GSA_OTA_STREET_CAPTURE") if DisplayServer.get_name() != "headless" else ""
	var captured_walk := false
	var captured_turn := false
	var tail_mesh := tail.get_child(0) as MeshInstance3D
	var hair_points := tail_mesh.mesh.get_faces()
	var shade_arrays := tail_mesh.mesh.surface_get_arrays(0)
	var shade_colors: PackedColorArray = shade_arrays[Mesh.ARRAY_COLOR]
	var changed := 0
	var minimum := 1.0
	for color in shade_colors:
		if color != Color.WHITE:
			changed += 1
			minimum = minf(minimum, color.b)
	if hair_points.size() != 300 or changed != 66 or minimum > 0.85 or not tail_mesh.material_override.vertex_color_use_as_albedo:
		push_error("Tied hair lost the localized pigment variation")
		quit(1)
		return
	print("GSA_OTA_TIED_HAIR_PIGMENT_SCOPE_PASS 66 100")
	var anchor := tail.position
	var tip := Vector3(0.0, -0.187, 0.011)
	var motion_px := 0.0
	var motion_mm := 0.0
	var rotation := 0.0
	var readable_frames := 0
	var turning_peak := 0.0
	var nape_margin := INF
	for tick in 680:
		await physics_frame
		if tail.position.distance_to(anchor) > 0.0001 or root.get_camera_3d() != camera:
			push_error("The tie slipped, or the test lost the walking camera")
			quit(1)
			return
		var moved := tail.to_global(tip)
		var rigid := crown.to_global(anchor + tip)
		motion_mm = maxf(motion_mm, moved.distance_to(rigid) * 1000.0)
		rotation = maxf(rotation, absf(tail.rotation.z))
		if tick % 5 == 0:
			for point in hair_points:
				var in_head := crown.to_local(tail_mesh.to_global(point))
				if in_head.y < 0.038:
					nape_margin = minf(nape_margin, in_head.z)
		var feet := model.to_global(Vector3.ZERO)
		var head := model.to_global(Vector3(0.0, 1.72, 0.0))
		var turn := absf(angle_difference(resident.rotation.y, PI))
		var turning := turn > 0.2 and turn < PI - 0.2
		if turning:
			turning_peak = maxf(turning_peak, absf(tail.rotation.z))
		if not camera.is_position_in_frustum(head):
			continue
		var size := camera.unproject_position(feet).distance_to(camera.unproject_position(head))
		if size < 75.0 or size > 155.0:
			continue
		var query := PhysicsRayQueryParameters3D.create(camera.global_position, head, 1, [walker.get_rid()])
		if not walker.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			continue
		readable_frames += 1
		var pixels := camera.unproject_position(moved).distance_to(camera.unproject_position(rigid))
		motion_px = maxf(motion_px, pixels)
		# Don't count movement hidden behind the resident's own face.
		var to_camera := (camera.global_position - head).normalized()
		var rear_or_profile := model._head_pivot.global_basis.z.normalized().dot(to_camera) >= -0.15
		if pixels > 1.7 and rear_or_profile and \
				((turning and not captured_turn) or (not turning and not captured_walk)):
			if not capture.is_empty():
				var shot := "tail-turn.png" if turning else "tail-walk.png"
				if not await _compare_tied_hair(tail_mesh,camera,capture,shot):
					push_error("Tied hair pigment did not stay local in the ordinary view")
					quit(1)
					return
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(capture.path_join(shot)) != OK:
					push_error("Could not save the ordinary-camera hair pose")
					quit(1)
					return
			captured_turn = captured_turn or turning
			captured_walk = captured_walk or not turning
	print("Ponytail: %.1f mm at the tip; %.2f px at street scale (%d frames); roll %.2f° (turn %.2f°)." % [
		motion_mm, motion_px, readable_frames, rad_to_deg(rotation), rad_to_deg(turning_peak)])
	print("Free hair never came closer than %.1f mm behind the head pivot below the tie." % (nape_margin * 1000.0))
	if motion_mm < 26.0 or motion_px < 1.2 or readable_frames < 40 or turning_peak < 0.12 or rotation > 0.25 or \
			not (captured_walk and captured_turn) or not is_finite(nape_margin) or nape_margin < 0.082:
		push_error("Secondary motion was missing, excessive or invisible at pedestrian distance")
		quit(1)
		return
	resident.set_process(false)
	resident.set_physics_process(false)
	model.walk(0.0, 0.0, resident._legs[0].length)
	for tick in 44:
		await physics_frame
	if tail.rotation.length() > 0.006:
		push_error("Tied hair failed to settle once the resident stopped")
		quit(1)
		return
	if not capture.is_empty():
		print("GSA_OTA_TIED_HAIR_PIGMENT_NATIVE_PASS 2")
	print("GSA_OTA_FREE_PONYTAIL_PASS")
	quit()

# Hold the actual walking-camera pose for a matched material-only pair.
func _compare_tied_hair(mesh: MeshInstance3D,camera: Camera3D,folder: String,shot: String) -> bool:
	var paint := mesh.material_override as StandardMaterial3D
	var bounds := Rect2()
	var first := true
	for point: Vector3 in mesh.mesh.get_faces():
		var pixel := camera.unproject_position(mesh.to_global(point))
		if first:
			bounds = Rect2(pixel,Vector2.ZERO)
			first = false
		else:
			bounds = bounds.expand(pixel)
	bounds = bounds.grow(3.0)
	var was_paused := paused
	paused = true
	paint.vertex_color_use_as_albedo = false
	await process_frame
	await RenderingServer.frame_post_draw
	var old := root.get_texture().get_image()
	paint.vertex_color_use_as_albedo = true
	await process_frame
	await RenderingServer.frame_post_draw
	var new := root.get_texture().get_image()
	paused = was_paused
	if old == null or new == null or old.get_size() != new.get_size():
		return false
	var inside := 0
	var outside := 0
	for y in old.get_height():
		for x in old.get_width():
			if old.get_pixel(x,y) == new.get_pixel(x,y):
				continue
			if bounds.has_point(Vector2(x,y)):
				inside += 1
			else:
				outside += 1
	var prefix := shot.trim_suffix(".png")
	if old.save_png(folder.path_join(prefix+"-pigment-before.png")) != OK or new.save_png(folder.path_join(prefix+"-pigment-after.png")) != OK:
		return false
	print("GSA_OTA_TIED_HAIR_PIGMENT_COMPARE ",prefix," ",inside," ",outside)
	return inside >= 3 and outside == 0
