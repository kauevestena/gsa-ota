extends "res://tests/drive_loop_smoke.gd"

const Walker = preload("res://street/walker.gd")
const SIZE := Vector2i(960, 540)
const SAMPLE_FRAMES := 8


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	for phase in [62, 63, 68]:
		var records := await _record(phase)
		if records.size() != SAMPLE_FRAMES:
			return _fail("Candidate did not return all actual replay frames")
		var walker := await _enter(phase, false)
		if walker == null:
			return _fail("Could not start the stock keyboard replay")
		var changed := 0
		for i in SAMPLE_FRAMES:
			await physics_frame
			if records[i][0] != _state(walker):
				return _fail("Actual candidate and stock body, ankles, contacts or camera differ")
			var person := walker._avatar
			var capture: Array = records[i][1]
			var old_bounds := _bounds(walker)
			var stock := _draw(walker)
			var modified := stock
			var bounds := old_bounds
			if not capture.is_empty():
				var side: int = capture[0]
				if person._cut_display[side] or person._display_heel_side == side:
					return _fail("The selected boot already has a stock presentation solver")
				var shoe: Node3D = person._shoes[side]
				var rig: Skeleton3D = person._trouser_rigs[side]
				var original := shoe.transform
				var previous_saved := [person._cut_saved_shoe[side], person._cut_saved_leg[side],
					person._cut_saved_pants[side], person._cut_saved_cuff[side]]
				if not person.show_cut_releasing_shoe(side, capture[1]):
					return _fail("Actual candidate's recorded visual target did not fit the same stock pose")
				bounds = bounds.merge(_bounds(walker))
				modified = _draw(walker)
				rig.set_bone_pose(0, person._cut_saved_leg[side])
				rig.set_bone_pose_rotation(1, person._cut_saved_pants[side])
				rig.set_bone_pose_rotation(2, person._cut_saved_cuff[side])
				shoe.transform = original
				person._cut_display[side] = false
				person._cut_saved_shoe[side] = previous_saved[0]
				person._cut_saved_leg[side] = previous_saved[1]
				person._cut_saved_pants[side] = previous_saved[2]
				person._cut_saved_cuff[side] = previous_saved[3]
			var repeat := _draw(walker)
			if stock.is_empty() or stock != repeat or stock.size() != modified.size():
				var img_diff := _different(stock, repeat, Rect2i(bounds).grow(17))
				print("GSA_PRIVATE_FLIGHT_STOCK_REPEAT ", JSON.stringify([phase, i, img_diff.x, img_diff.y]))
				return _fail("Same-frame stock A/A is not exact")
			if records[i][0] != _state(walker):
				return _fail("Display comparison changed physical motion")
			var area := Rect2i(bounds).grow(17).intersection(Rect2i(Vector2i.ZERO, SIZE))
			var found := _different(stock, modified, area)
			if found.x < 0 or found.y > maxi(180, int(found.x * 0.40)):
				return _fail("Modified pixels escaped the original lower-body frame")
			changed += int(found.x >= 40)
			print("GSA_PRIVATE_FLIGHT_NATIVE ", JSON.stringify([phase, i, found.x, found.y, capture.size()]))
		if (phase == 68 and changed != 0) or (phase != 68 and changed < 2):
			return _fail("The unplanted rejoin must show, and must not change the held-toe-off control")
		_key(KEY_S, false)
	unload_current_scene()
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	print("GSA_PRIVATE_JOG_FLIGHT_NATIVE_PASS 24")
	quit()


func _enter(phase: int, enabled: bool) -> Walker:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker := current_scene.get_node("Walker") as Walker
	if walker == null or root.get_camera_3d() == null:
		return null
	walker._private_flight_enabled = enabled
	_key(KEY_W, true)
	for i in phase:
		await physics_frame
	_key(KEY_W, false)
	_key(KEY_S, true)
	return walker


func _record(phase: int) -> Array:
	var walker := await _enter(phase, true)
	if walker == null:
		return []
	var result := []
	for i in SAMPLE_FRAMES:
		await physics_frame
		result.append([_state(walker), walker._private_flight_presentation.duplicate()])
	_key(KEY_S, false)
	return result


func _state(actor: Walker) -> Array:
	var person := actor._avatar
	return [actor.global_transform, actor.velocity, actor.is_on_floor(), actor.is_on_wall(),
		person.global_transform, person._ankles[0].global_transform, person._ankles[1].global_transform,
		root.get_camera_3d().global_transform, actor._shoe_held.duplicate(), actor._in_stance.duplicate()]


func _bounds(actor: Walker) -> Rect2:
	var camera := root.get_camera_3d()
	var person := actor._avatar
	var crop := Rect2()
	var initialized := false
	for side in 2:
		var pose: Transform3D = person._shoes[side].global_transform
		for point: Vector3 in [pose * Walker.PACE_RELEASE_HEEL, pose * Walker.PACE_RELEASE_TOE,
				person._hips[side].global_position]:
			var pixel := camera.unproject_position(point)
			crop = crop.expand(pixel) if initialized else Rect2(pixel, Vector2.ONE)
			initialized = true
	return crop


func _draw(actor: Walker) -> PackedByteArray:
	for rig: Skeleton3D in actor._avatar._trouser_rigs:
		rig.force_update_all_bone_transforms()
		rig.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	RenderingServer.force_draw(true, 0.0)
	var frame := root.get_texture().get_image()
	return frame.get_data() if frame != null and frame.get_size() == SIZE else PackedByteArray()


func _different(a: PackedByteArray, b: PackedByteArray, area: Rect2i) -> Vector2i:
	if a.is_empty() or a.size() != b.size():
		return Vector2i(-1, -1)
	var channels := a.size() / (SIZE.x * SIZE.y)
	var changed := Vector2i.ZERO
	for p in SIZE.x * SIZE.y:
		var at := p * channels
		if a[at] == b[at] and a[at+1] == b[at+1] and a[at+2] == b[at+2]:
			continue
		changed.x += 1
		changed.y += int(not area.has_point(Vector2i(p % SIZE.x, p / SIZE.x)))
	return changed
