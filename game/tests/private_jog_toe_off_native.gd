extends "res://tests/drive_loop_smoke.gd"
const Walker = preload("res://street/walker.gd")
const SAMPLES := [0,1,2,3,4,8]
const VIEW := Vector2i(960,540)


func _run() -> void:
	for phase in [62, 68, 71]:
		var frames := await _take(phase)
		if frames.size() != SAMPLES.size():
			return _fail("Missing matched render samples")
		var visible := 0
		for k in frames.size():
			var row: Array = frames[k]
			if row[0] != row[1] or row[0] != row[2]:
				return _fail("Physical body, ankles, camera, or contact flags changed")
			var clean: PackedByteArray = row[3]
			var repeat: PackedByteArray = row[5]
			var bounds: Rect2i = row[6]
			if clean != repeat:
				print("GSA_PRIVATE_JOG_NATIVE_AA ", JSON.stringify([phase, SAMPLES[k], _compare(clean, repeat, bounds)]))
				return _fail("Repeated stock view is not deterministic")
			var change := _compare(clean, row[4], bounds)
			print("GSA_PRIVATE_JOG_NATIVE_RGB ", JSON.stringify([phase, SAMPLES[k], change]))
			if change[0] < 0 or change[1] > maxi(200, int(change[0] * 0.35)):
				return _fail("Too many differences outside the normal lower-body crop")
			if change[0] > 12:
				visible += 1
		if (phase == 62 and visible != 0) or (phase != 62 and visible < 2):
			return _fail("Unexpected scope or insufficient visible jog changes")
	print("GSA_PRIVATE_JOG_TOE_OFF_NATIVE_PASS 18")
	quit()


func _take(phase: int) -> Array:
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
	if walker == null:
		return []
	var camera := current_scene.get_node("Camera") as Camera3D
	walker._private_toe_off_enabled = true
	walker._private_toe_off_render_probe = true
	_key(KEY_W, true)
	for i in phase:
		await physics_frame
	_key(KEY_W, false)
	_key(KEY_S, true)
	var frames := []
	var reversal_tick := Engine.get_physics_frames()
	for i in 17:
		# Input was dispatched at a physics-frame boundary. Observe the
		# first finished pose before advancing to the next physics tick.
		if i > 0:
			await physics_frame
		if not i in SAMPLES:
			continue
		await process_frame
		var initial := _physics(walker, camera)
		var stock_bounds := _bounds(walker, camera)
		var stock := _frame(walker)
		var actor := walker._avatar
		# The real earlier-toe-off helper is applied only when it can be
		# isolated from the existing unrelated stock airborne adjustments.
		var isolated := not actor._cut_display[0] and not actor._cut_display[1]
		var prepared := 0
		var shown := 0
		if isolated:
			for side in 2:
				var pose = walker._private_toe_off_prepared[side]
				if pose is Transform3D:
					prepared += 1
					shown += int(actor.show_cut_releasing_shoe(side, pose))
		print("GSA_PRIVATE_JOG_NATIVE_PREPARED ", JSON.stringify([phase, i, Engine.get_physics_frames()-reversal_tick, prepared, shown]))
		var incoming := _physics(walker, camera)
		var alternate_bounds := _bounds(walker, camera)
		var alternate := _frame(walker)
		if isolated:
			actor.clear_cut_air_shoes()
		var recovered := _physics(walker, camera)
		var repeated := _frame(walker)
		if stock.is_empty() or alternate.is_empty() or repeated.is_empty():
			return []
		frames.append([initial, incoming, recovered, stock, alternate, repeated,
			Rect2i(stock_bounds.merge(alternate_bounds)).grow(17).intersection(Rect2i(Vector2i.ZERO, VIEW))])
	_key(KEY_S, false)
	return frames


func _frame(walker: Walker) -> PackedByteArray:
	for rig: Skeleton3D in walker._avatar._trouser_rigs:
		rig.force_update_all_bone_transforms()
		rig.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()


func _physics(walker: Walker, camera: Camera3D) -> Array:
	var body := walker._avatar
	return [walker.global_transform, walker.velocity, camera.global_transform,
		body.global_transform, body._ankles[0].global_transform, body._ankles[1].global_transform,
		walker._shoe_held.duplicate(), walker._in_stance.duplicate()]


func _bounds(walker: Walker, camera: Camera3D) -> Rect2:
	var box := Rect2()
	var first := true
	for side in 2:
		var model = walker._avatar
		var shoe: Transform3D = model._shoes[side].global_transform
		for pos: Vector3 in [shoe * Walker.PACE_RELEASE_HEEL, shoe * Walker.PACE_RELEASE_TOE,
				model._hips[side].global_position]:
			var uv := camera.unproject_position(pos)
			if first:
				box = Rect2(uv, Vector2.ONE)
				first = false
			else:
				box = box.expand(uv)
	return box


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
