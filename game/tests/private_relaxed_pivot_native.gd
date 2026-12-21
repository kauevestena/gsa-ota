extends "res://tests/drive_loop_smoke.gd"
const Walker = preload("res://street/walker.gd")
const SAMPLES := [1, 3, 5, 7, 9, 11]
const VIEW := Vector2i(960, 540)


func _run() -> void:
	for phase in [53, 71]:
		var live := await _take(phase, true)
		var control := await _take(phase, false)
		if live.size() != SAMPLES.size() or control.size() != live.size():
			return _fail("Missing independently driven turn samples")
		var compared := await _take(phase, false, live, control)
		if compared.size() != SAMPLES.size():
			return _fail("Same-world comparison or exact restored-stock controls did not pass")
		var visible := 0
		for k in compared.size():
			print("GSA_PRIVATE_PIVOT_MATCHED_POSE_RGB ", JSON.stringify([phase, SAMPLES[k], compared[k]]))
			if compared[k][0] > 12:
				visible += 1
		if visible < 3:
			return _fail("The lower-leg change is not visible at normal walking distance")
	print("GSA_PRIVATE_PIVOT_MATCHED_POSE_PASS 12")
	quit()


func _take(phase: int, candidate: bool, live: Array = [], control: Array = []) -> Array:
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
	var frames := []
	for i in 17:
		await physics_frame
		if not i in SAMPLES:
			continue
		await RenderingServer.frame_post_draw
		var motion := [walker.global_transform, camera.global_transform, walker._avatar.global_transform,
			walker._shoe_held.duplicate(), walker._in_stance.duplicate()]
		var nodes: Array[Node3D] = []
		var transforms: Array[Transform3D] = []
		_collect(walker._avatar._leg_rig, nodes, transforms)
		if live.is_empty():
			frames.append([motion, transforms])
			# Match the comparison run's paused draw cadence so the next
			# physics sample receives the same idle/process handoff.
			paused = true
			for draw in 3:
				await RenderingServer.frame_post_draw
			paused = false
			continue
		var sample := frames.size()
		if control[sample][0] != motion or live[sample][0] != motion 				or control[sample][1] != transforms or live[sample][1].size() != transforms.size():
			printerr("GSA_PRIVATE_PIVOT_MATCHED_CONTROL ", phase, " ", i, " ", [control[sample][0] == motion,
				live[sample][0] == motion, control[sample][1] == transforms])
			break
		paused = true
		await RenderingServer.frame_post_draw
		var before := _pixels()
		var shoes := _bounds(walker, camera)
		_set_nodes(nodes, live[sample][1])
		var moved := _bounds(walker, camera)
		await RenderingServer.frame_post_draw
		var candidate_pixels := _pixels()
		_set_nodes(nodes, transforms)
		await RenderingServer.frame_post_draw
		var restored := _pixels()
		paused = false
		if before.is_empty() or not before == restored or candidate_pixels.is_empty():
			printerr("GSA_PRIVATE_PIVOT_MATCHED_STOCK ", phase, " ", i,
				" before/restored/candidate sizes ", [before.size(), restored.size(), candidate_pixels.size()])
			break
		var limit := shoes.merge(moved).grow(15).intersection(Rect2i(Vector2i.ZERO, VIEW))
		frames.append(_compare(before, candidate_pixels, limit))
	_key(KEY_S, false)
	_key(KEY_SHIFT, false)
	return frames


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
