extends "res://tests/drive_loop_smoke.gd"
const Walker = preload("res://street/walker.gd")
const SAMPLES := [1, 3, 5, 7, 9, 11]
const VIEW := Vector2i(960, 540)


func _run() -> void:
	for phase in [53, 71]:
		var visible := 0
		for step in SAMPLES:
			# Never resume a run after altering its physical rig nodes.
			# Each terminal frame starts again from the actual keyboard path.
			var live := await _take(phase, step, true)
			var control := await _take(phase, step, false)
			if live.size() != 2 or control.size() != 2:
				return _fail("Missing independently driven terminal frame")
			var compared := await _take(phase, step, false, live, control)
			if compared.size() != 4 or compared[0] < 0:
				return _fail("The terminal comparison or restored stock render differs")
			print("GSA_PRIVATE_PIVOT_MATCHED_POSE_RGB ", JSON.stringify([phase, step, compared]))
			if compared[0] > 12:
				visible += 1
		if visible < 3:
			return _fail("The lower-leg change is not visible at normal walking distance")
	print("GSA_PRIVATE_PIVOT_MATCHED_POSE_PASS 12")
	quit()


func _take(phase: int, step: int, candidate: bool, live: Array = [], control: Array = []) -> Array:
	if change_scene_to_file("res://Title.tscn") != OK:
		return []
	await scene_changed
	var button: Button = current_scene.get_node("Center/Content/Street")
	button.grab_focus()
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	for i in 120:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://street/street.tscn":
			break
		await process_frame
	if not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://street/street.tscn":
		return []
	var walker := current_scene.get_node_or_null("Walker") as Walker
	var camera := current_scene.get_node("Camera") as Camera3D
	if walker == null:
		return []
	walker._trial_reverse_enabled = candidate
	_key(KEY_SHIFT, true)
	_key(KEY_W, true)
	for i in phase:
		await physics_frame
	_key(KEY_W, false)
	_key(KEY_S, true)
	for i in step + 1:
		await physics_frame
	await RenderingServer.frame_post_draw
	var motion := [walker.global_transform, camera.global_transform, walker._avatar.global_transform,
		walker._shoe_held.duplicate(), walker._in_stance.duplicate()]
	var nodes: Array[Node3D] = []
	var transforms: Array[Transform3D] = []
	_collect(walker._avatar._leg_rig, nodes, transforms)
	var result := []
	if live.is_empty():
		result = [motion, transforms]
	elif control[0] != motion or live[0] != motion or control[1] != transforms \
			or live[1].size() != transforms.size():
		var different := []
		for i in transforms.size():
			if control[1][i] != transforms[i]:
				different.append([i, transforms[i].origin.distance_to(control[1][i].origin),
					transforms[i].basis.x.distance_to(control[1][i].basis.x)])
		printerr("GSA_PRIVATE_PIVOT_TERMINAL_CONTROL ", phase, " ", step, " ", [control[0] == motion,
			live[0] == motion, control[1] == transforms, different])
	else:
		paused = true
		await RenderingServer.frame_post_draw
		var before := _pixels()
		var shoes := _bounds(walker, camera)
		_set_nodes(nodes, live[1])
		var moved := _bounds(walker, camera)
		await RenderingServer.frame_post_draw
		var candidate_pixels := _pixels()
		_set_nodes(nodes, transforms)
		await RenderingServer.frame_post_draw
		var restored := _pixels()
		paused = false
		if before.is_empty() or not before == restored or candidate_pixels.is_empty():
			printerr("GSA_PRIVATE_PIVOT_TERMINAL_STOCK ", phase, " ", step,
				" before/restored/candidate sizes ", [before.size(), restored.size(), candidate_pixels.size()])
		else:
			var limit := shoes.merge(moved).grow(15).intersection(Rect2i(Vector2i.ZERO, VIEW))
			result = _compare(before, candidate_pixels, limit)
	_key(KEY_S, false)
	_key(KEY_SHIFT, false)
	return result


# Identical authored depth-first rig order, independent of generated node names.
func _collect(branch: Node, nodes: Array[Node3D], poses: Array[Transform3D]) -> void:
	if branch is Node3D:
		nodes.append(branch)
		poses.append(branch.transform)
	for kid in branch.get_children():
		_collect(kid, nodes, poses)


func _set_nodes(nodes: Array[Node3D], poses: Array[Transform3D]) -> void:
	for i in nodes.size():
		nodes[i].transform = poses[i]


func _bounds(walker: Walker, camera: Camera3D) -> Rect2i:
	var bounds := Rect2()
	var first := true
	for side in 2:
		var model = walker._avatar
		var shoe: Transform3D = model._shoes[side].global_transform
		for pos: Vector3 in [shoe * Walker.PACE_RELEASE_HEEL, shoe * Walker.PACE_RELEASE_TOE,
				model._hips[side].global_position]:
			var uv := camera.unproject_position(pos)
			if first:
				bounds = Rect2(uv, Vector2.ONE)
				first = false
			else:
				bounds = bounds.expand(uv)
	return Rect2i(bounds)


func _pixels() -> PackedByteArray:
	var img := root.get_texture().get_image()
	return PackedByteArray() if img == null or img.get_size() != VIEW else img.get_data()


func _compare(a: PackedByteArray, b: PackedByteArray, bounds: Rect2i) -> Array:
	if a.size() != b.size() or a.size() % (VIEW.x * VIEW.y) != 0:
		return [-1, -1, -1, []]
	var channels := a.size() / (VIEW.x * VIEW.y)
	var within := 0
	var outside := 0
	var strongest := 0
	var outside_min := VIEW
	var outside_max := Vector2i(-1, -1)
	for i in range(VIEW.x * VIEW.y):
		var p := i * channels
		var m := maxi(absi(a[p] - b[p]), maxi(absi(a[p + 1] - b[p + 1]), absi(a[p + 2] - b[p + 2])))
		if m > 0:
			strongest = maxi(strongest, m)
			var at := Vector2i(i % VIEW.x, i / VIEW.x)
			if bounds.has_point(at):
				within += 1
			else:
				outside += 1
				outside_min = outside_min.min(at)
				outside_max = outside_max.max(at)
	return [within, outside, strongest, [outside_min.x, outside_min.y, outside_max.x, outside_max.y]]
