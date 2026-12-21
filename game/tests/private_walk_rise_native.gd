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
		for i in 10:
			await physics_frame
			if i < 4 or i == 9:
				continue
			var receipt: Array = trial[i - 4]
			if receipt[0] != _state(walker):
				return _fail("Candidate changed an unrelated camera or body pose")
			var stock_pose := _torso(walker)
			var old_bounds := _torso_bounds(walker)
			if not _waist_tracks_pelvis(walker) or absf(receipt[1] - stock_pose) > 0.055:
				return _fail("The original waist pin moved or chest deflection exceeded 55 mm")
			if census:
				if stock_pose != receipt[1]:
					changed += 1
				continue
			var stock := _draw(walker)
			_set_torso(walker, receipt[1])
			var bounds := old_bounds.merge(_torso_bounds(walker))
			if not _waist_tracks_pelvis(walker):
				return _fail("The hem stopped following the unchanged pelvis in the trial")
			var modified := _draw(walker)
			_set_torso(walker, stock_pose)
			var repeat := _draw(walker)
			if stock.is_empty() or stock != repeat or stock.size() != modified.size():
				return _fail("Same-frame baseline A/A was not pixel-exact")
			var crop := Rect2i(bounds.grow(14)).intersection(Rect2i(Vector2i.ZERO, SIZE))
			var differences := _different(stock, modified, crop)
			if differences.y > maxi(25, int(differences.x * 0.08)) or receipt[0] != _state(walker):
				return _fail("Change escaped the projected arms or altered camera/feet")
			if differences.x - differences.y >= 20:
				changed += 1
			print("GSA_PRIVATE_WALK_RISE_PIXELS ", JSON.stringify([scenario[0], scenario[1], i, differences.x, differences.y]))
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
	print("GSA_PRIVATE_WALK_RISE_NATIVE_PASS 20" if not census else "GSA_PRIVATE_WALK_RISE_TRANSFORM_PASS 20")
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
	walker._private_walk_rise_enabled = enabled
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
	for i in 9:
		await physics_frame
		if i >= 4:
			result.append([_state(walker), _torso(walker)])
	_key(next, false)
	_key(KEY_SHIFT, false)
	return result


func _state(w: Walker) -> Array:
	var a := w._avatar
	return [w.global_transform, w.velocity, w.is_on_floor(), w.is_on_wall(), a.global_transform,
		a._head_pivot.global_transform.basis, a._leg_rig.global_transform, a._ankles[0].global_transform, a._ankles[1].global_transform,
		a._shoes[0].global_transform, a._shoes[1].global_transform, w._shoe_held.duplicate(),
		w._in_stance.duplicate(), root.get_camera_3d().global_transform]


func _torso(w: Walker) -> float:
	return w._avatar._body.position.y


func _set_torso(w: Walker, y: float) -> void:
	var a := w._avatar
	a._body.position.y = y
	a._fit_waist()
	a._waist_rig.force_update_all_bone_transforms()
	a._waist_rig.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)


func _waist_tracks_pelvis(w: Walker) -> bool:
	var a := w._avatar
	var actual := a._waist_rig.to_global(a._waist_rig.get_bone_pose(1).origin)
	return actual.distance_to(a._leg_rig.global_position) <= 0.0002


func _torso_bounds(w: Walker) -> Rect2:
	var camera := root.get_camera_3d()
	var a := w._avatar
	var crop := Rect2(camera.unproject_position(a._head_pivot.global_position), Vector2.ONE)
	for x in [-0.52, 0.52]:
		for y in [0.77, 1.88]:
			for z in [-0.24, 0.25]:
				crop = crop.expand(camera.unproject_position(a._body.to_global(Vector3(x, y, z))))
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
