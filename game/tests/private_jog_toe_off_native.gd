extends "res://tests/drive_loop_smoke.gd"
const Walker = preload("res://street/walker.gd")
const SAMPLES := [0,1,2,3,4,8]
const VIEW := Vector2i(960,540)


func _run() -> void:
	for phase in [62, 68, 71]:
		var a := await _take(phase, false)
		var native := await _take(phase, true)
		var repeat := await _take(phase, false)
		if a.size() != SAMPLES.size() or native.size() != a.size() or repeat.size() != a.size():
			return _fail("Missing numeric jog render witnesses")
		var visible := 0
		for k in a.size():
			if a[k][0] != native[k][0] or a[k][0] != repeat[k][0]:
				return _fail("Physical body, ankles, camera, or contact flags changed")
			if a[k][1] != repeat[k][1]:
				return _fail("Repeated stock view is not deterministic")
			var bounds: Rect2i = a[k][2].merge(native[k][2]).grow(17).intersection(Rect2i(Vector2i.ZERO, VIEW))
			var change := _compare(a[k][1], native[k][1], bounds)
			print("GSA_PRIVATE_JOG_NATIVE_RGB ", JSON.stringify([phase, SAMPLES[k], change]))
			if change[0] < 0 or change[1] > maxi(200, int(change[0] * 0.35)):
				return _fail("Too many differences outside the normal lower-body crop")
			if change[0] > 12:
				visible += 1
		if (phase == 62 and visible != 0) or (phase != 62 and visible < 2):
			return _fail("Unexpected scope or insufficient visible jog changes")
	print("GSA_PRIVATE_JOG_TOE_OFF_NATIVE_PASS 18")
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
	walker._private_toe_off_enabled = candidate
	_key(KEY_SHIFT,false)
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
		var body := walker._avatar
		frames.append([[walker.global_transform, walker.velocity, camera.global_transform,
			body.global_transform, body._ankles[0].global_transform, body._ankles[1].global_transform,
			walker._shoe_held.duplicate(), walker._in_stance.duplicate()],img.get_data(),Rect2i(bounds)])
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
