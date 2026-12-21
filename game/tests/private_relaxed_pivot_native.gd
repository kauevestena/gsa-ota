extends "res://tests/drive_loop_smoke.gd"
const Walker = preload("res://street/walker.gd")
const SAMPLES := [1,3,5,7,9,11]
const VIEW := Vector2i(960,540)


func _run() -> void:
	for phase in [53,71]:
		var a := await _take(phase,false)
		var native := await _take(phase,true)
		var a2 := await _take(phase,false)
		if a.size() != SAMPLES.size() or native.size() != a.size() or a2.size() != a.size():
			return _fail("Missing native turn frames")
		var visibly_changed := 0
		for k in a.size():
			if a[k][0] != native[k][0] or a[k][0] != a2[k][0]:
				return _fail("Control body, camera or contact state changed")
			if a[k][1] != a2[k][1]:
				return _fail("Repeated stock view is not deterministic")
			var rect: Rect2i = a[k][2].merge(native[k][2]).grow(15).intersection(Rect2i(Vector2i.ZERO,VIEW))
			var result := _compare(a[k][1],native[k][1],rect)
			print("GSA_PRIVATE_PIVOT_NATIVE_RGB ", JSON.stringify([phase,SAMPLES[k],result]))
			if result[0] > 12:
				visibly_changed += 1
		if visibly_changed < 3:
			return _fail("The relaxed pivot is not visible at ordinary walking distance")
	print("GSA_PRIVATE_PIVOT_NATIVE_SCOPE_PASS 12")
	quit()


func _take(phase: int, candidate: bool) -> Array:
	if change_scene_to_file("res://Title.tscn") != OK:
		return []
	await scene_changed
	var button: Button = current_scene.get_node("Center/Content/Street")
	button.grab_focus()
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	for i in 120:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://street/street.tscn":
			break
		await process_frame
	if not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://street/street.tscn":
		return []
	var walker := current_scene.get_node_or_null("Walker") as Walker
	if walker == null:
		return []
	var camera := current_scene.get_node("Camera") as Camera3D
	walker._trial_reverse_enabled = candidate
	_key(KEY_SHIFT,true)
	_key(KEY_W,true)
	for i in phase:
		await physics_frame
	_key(KEY_W,false)
	_key(KEY_S,true)
	var frames := []
	for i in 17:
		await physics_frame
		if not i in SAMPLES:
			continue
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img == null or img.get_size() != VIEW:
			return []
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
		frames.append([[walker.global_transform,camera.global_transform,walker._shoe_held.duplicate(),
			walker._in_stance.duplicate()],img.get_data(),Rect2i(bounds)])
	_key(KEY_S,false)
	_key(KEY_SHIFT,false)
	return frames


func _compare(a: PackedByteArray,b: PackedByteArray,bounds: Rect2i) -> Array:
	if a.size() != b.size() or a.size() % (VIEW.x * VIEW.y) != 0:
		return [-1,-1,-1]
	var channels := a.size() / (VIEW.x * VIEW.y)
	var within := 0
	var outside := 0
	var strongest := 0
	for i in range(VIEW.x * VIEW.y):
		var p := i*channels
		var m := maxi(absi(a[p]-b[p]),maxi(absi(a[p+1]-b[p+1]),absi(a[p+2]-b[p+2])))
		if m > 0:
			strongest = maxi(strongest,m)
			if bounds.has_point(Vector2i(i % VIEW.x,i / VIEW.x)):
				within += 1
			else:
				outside += 1
	return [within,outside,strongest]
