extends "res://tests/walk_reverse_release_smoke.gd"

const SIZE := Vector2i(960, 540)


func _run() -> void:
	var census := "--census-only" in OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	var visible := 0
	for scenario in [[66, KEY_S, true], [67, KEY_S, true], [67, KEY_A, false], [67, KEY_D, false]]:
		var trial := await _record(scenario[0], scenario[1])
		if trial.size() != 5:
			return _fail("Candidate did not return all frames")
		var walker := await _enter(scenario[0], scenario[1], false)
		if walker == null:
			return _fail("Could not enter the reference walk")
		var changed := 0
		for i in 5:
			await physics_frame
			if i >= 5:
				continue
			var receipt: Array = trial[i]
			if receipt[0] != _state(walker):
				return _fail("Candidate changed an unrelated camera or body pose")
			var stock_pose := _head_yaw(walker)
			var old_bounds := _gaze_bounds(walker)
			if census:
				if stock_pose != receipt[1]:
					changed += 1
				continue
			var stock := _draw(walker)
			_set_head_yaw(walker, receipt[1])
			var bounds := old_bounds.merge(_gaze_bounds(walker))
			var modified := _draw(walker)
			_set_head_yaw(walker, stock_pose)
			var repeat := _draw(walker)
			if stock.is_empty() or stock != repeat or stock.size() != modified.size():
				return _fail("Same-frame baseline A/A was not pixel-exact")
			var crop := Rect2i(bounds.grow(14)).intersection(Rect2i(Vector2i.ZERO, SIZE))
			var differences := _different(stock, modified, crop)
			if differences.y > maxi(12, int(differences.x * 0.13)) or receipt[0] != _state(walker):
				return _fail("Change escaped the projected arms or altered camera/feet")
			if differences.x - differences.y >= 12:
				changed += 1
			print("GSA_PRIVATE_WALK_GAZE_PIXELS ", JSON.stringify([scenario[0], scenario[1], i, differences.x, differences.y]))
		_key(scenario[1], false)
		_key(KEY_SHIFT, false)
		if (scenario[2] and changed < 1) or (not scenario[2] and changed != 0):
			return _fail("Expected change must be visible and inactive controls must remain exact")
		if scenario[2]:
			visible += changed
	unload_current_scene()
	RenderingServer.render_loop_enabled = true
	for tick in 4:
		await process_frame
	print("GSA_PRIVATE_WALK_GAZE_NATIVE_PASS 20" if not census else "GSA_PRIVATE_WALK_GAZE_TRANSFORM_PASS 20")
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
	walker._private_walk_gaze_enabled = enabled
	walker.global_position = Vector3(-24.0, 0.902, 10.0)
	for tick in 18:
		await physics_frame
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
	for i in 5:
		await physics_frame
		result.append([_state(walker), _head_yaw(walker)])
	_key(next, false)
	_key(KEY_SHIFT, false)
	return result


func _state(w: Walker) -> Array:
	var a := w._avatar
	return [w.global_transform, w.velocity, w.is_on_floor(), w.is_on_wall(), a.global_transform,
		a._head_pivot.global_position, a._body.global_transform, a._eye_step,
		a.wheel_palm_position(0), a.wheel_palm_position(1), a._ankles[0].global_transform, a._ankles[1].global_transform,
		a._shoes[0].global_transform, a._shoes[1].global_transform, w._shoe_held.duplicate(),
		w._in_stance.duplicate(), root.get_camera_3d().global_transform]


func _head_yaw(w: Walker) -> float:
	return w._avatar._head_pivot.rotation.y


func _set_head_yaw(w: Walker, yaw: float) -> void:
	var a := w._avatar
	a._head_pivot.rotation.y = yaw
	a._fit_neck()
	a._neck_rig.force_update_all_bone_transforms()
	a._neck_rig.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)


func _gaze_bounds(w: Walker) -> Rect2:
	var camera := root.get_camera_3d()
	var a := w._avatar
	var cap := a._head_pivot.global_position
	var result := Rect2(camera.unproject_position(cap), Vector2.ONE)
	for x in [-0.20, 0.20]:
		for y in [-0.14, 0.31]:
			for z in [-0.24, 0.17]:
				result = result.expand(camera.unproject_position(cap + Vector3(x, y, z)))
	return result


func _draw(_w: Walker) -> PackedByteArray:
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
