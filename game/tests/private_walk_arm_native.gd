extends "res://tests/walk_reverse_release_smoke.gd"

const SIZE := Vector2i(960, 540)


func _run() -> void:
	var census := "--census-only" in OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	var visible := 0
	for scenario in [[66, KEY_S, true], [67, KEY_S, true], [74, KEY_S, false], [67, KEY_A, false]]:
		var trial := await _record(scenario[0], scenario[1])
		if trial.size() != 5:
			return _fail("Candidate did not return all frames")
		var walker := await _enter(scenario[0], scenario[1], false)
		if walker == null:
			return _fail("Could not enter the reference walk")
		var changed := 0
		for i in 11:
			await physics_frame
			if i < 5 or i == 10:
				continue
			var receipt: Array = trial[i - 5]
			if receipt[0] != _state(walker):
				return _fail("Candidate changed an unrelated camera or body pose")
			var stock_pose := _arms(walker)
			var old_bounds := _arm_bounds(walker)
			if census:
				if stock_pose != receipt[1]:
					changed += 1
				continue
			var stock := _draw(walker)
			_set_arms(walker, receipt[1])
			var bounds := old_bounds.merge(_arm_bounds(walker))
			var modified := _draw(walker)
			_set_arms(walker, stock_pose)
			var repeat := _draw(walker)
			if stock.is_empty() or stock != repeat or stock.size() != modified.size():
				return _fail("Same-frame baseline A/A was not pixel-exact")
			var crop := Rect2i(bounds.grow(14)).intersection(Rect2i(Vector2i.ZERO, SIZE))
			var differences := _different(stock, modified, crop)
			if differences.y > maxi(75, int(differences.x * 0.34)) or receipt[0] != _state(walker):
				return _fail("Change escaped the projected arms or altered camera/feet")
			if differences.x - differences.y >= 20:
				changed += 1
			print("GSA_PRIVATE_WALK_ARM_PIXELS ", JSON.stringify([scenario[0], scenario[1], i, differences.x, differences.y]))
		_key(scenario[1], false)
		_key(KEY_SHIFT, false)
		if (scenario[2] and changed < 2) or (not scenario[2] and changed != 0):
			return _fail("Expected change must be visible and inactive controls must remain exact")
		if scenario[2]:
			visible += changed
	unload_current_scene()
	RenderingServer.render_loop_enabled = true
	for tick in 4:
		await process_frame
	print("GSA_PRIVATE_WALK_ARM_NATIVE_PASS 20" if not census else "GSA_PRIVATE_WALK_ARM_TRANSFORM_PASS 20")
	quit()


func _enter(phase: int, next: Key, enabled: bool) -> Walker:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return null
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as Walker
	if walker == null or root.get_camera_3d() == null:
		return null
	walker._private_walk_arm_enabled = enabled
	_key(KEY_SHIFT, true)
	_key(KEY_W, true)
	for tick in phase:
		await physics_frame
	_key(KEY_W, false)
	_key(next, true)
	return walker


func _record(phase: int, next: Key) -> Array:
	var walker := await _enter(phase, next, true)
	if walker == null:
		return []
	var result := []
	for i in 10:
		await physics_frame
		if i >= 5:
			result.append([_state(walker), _arms(walker)])
	_key(next, false)
	_key(KEY_SHIFT, false)
	return result


func _state(w: Walker) -> Array:
	var a := w._avatar
	return [w.global_transform, w.velocity, w.is_on_floor(), w.is_on_wall(), a.global_transform,
		a._head_pivot.global_transform, a._ankles[0].global_transform, a._ankles[1].global_transform,
		a._shoes[0].global_transform, a._shoes[1].global_transform, w._shoe_held.duplicate(),
		w._in_stance.duplicate(), root.get_camera_3d().global_transform]


func _arms(w: Walker) -> Array:
	var a := w._avatar
	var result := []
	for side in 2:
		var rig: Skeleton3D = a._arm_rigs[side]
		var bones := []
		for i in rig.get_bone_count():
			bones.append([rig.get_bone_pose_position(i), rig.get_bone_pose_rotation(i), rig.get_bone_pose_scale(i)])
		result.append([a._shoulders[side].transform, bones])
	return result


func _set_arms(w: Walker, poses: Array) -> void:
	var a := w._avatar
	for side in 2:
		var rig: Skeleton3D = a._arm_rigs[side]
		a._shoulders[side].transform = poses[side][0]
		for i in rig.get_bone_count():
			rig.set_bone_pose_position(i, poses[side][1][i][0])
			rig.set_bone_pose_rotation(i, poses[side][1][i][1])
			rig.set_bone_pose_scale(i, poses[side][1][i][2])


func _arm_bounds(w: Walker) -> Rect2:
	var camera := root.get_camera_3d()
	var a := w._avatar
	var crop := Rect2(camera.unproject_position(a._shoulders[0].global_position), Vector2.ONE)
	for side in 2:
		var rig: Skeleton3D = a._arm_rigs[side]
		for point: Vector3 in [a._shoulders[side].global_position,
				rig.to_global(rig.get_bone_pose(1).origin), a.wheel_palm_position(side)]:
			crop = crop.expand(camera.unproject_position(point))
	return crop


func _draw(w: Walker) -> PackedByteArray:
	for rig: Skeleton3D in w._avatar._arm_rigs:
		rig.force_update_all_bone_transforms()
		rig.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	RenderingServer.force_draw(true, 0.0)
	var frame := root.get_texture().get_image()
	return frame.get_data() if frame != null and frame.get_size() == SIZE else PackedByteArray()


func _different(a: PackedByteArray, b: PackedByteArray, crop: Rect2i) -> Vector2i:
	var result := Vector2i.ZERO
	var channels := a.size() / (SIZE.x * SIZE.y)
	for p in SIZE.x * SIZE.y:
		var at := p * channels
		if a[at] == b[at] and a[at+1] == b[at+1] and a[at+2] == b[at+2]:
			continue
		result.x += 1
		result.y += int(not crop.has_point(Vector2i(p % SIZE.x, p / SIZE.x)))
	return result
