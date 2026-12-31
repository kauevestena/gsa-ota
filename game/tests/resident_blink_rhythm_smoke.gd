extends "res://tests/street_cast_review.gd"
## Cadence only: uses the stock rig, gait, lighting and eye paint.
const Human = preload("res://street/street_human.gd")
const VIEW := Vector2i(960, 540)
const ROUTE := [[KEY_D, 445], [KEY_W, 520], [0, 1500]]
var _framing := "--framing-only" in OS.get_cmdline_user_args()


func _run() -> void:
	root.size = VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Street lost keyboard focus")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var residents: Node = current_scene.get_node("Pedestrians")
	if residents.get_child_count() != 5:
		return _fail("Expected the stock five residents")
	for resident in residents.get_children():
		var model := resident.get_node("StreetHuman") as Human
		if not _validate_cadence(model):
			return _fail("Resident cadence lost the exact closure or deterministic pauses")
	var surveyor := current_scene.get_node("Walker").get_node("StreetHuman") as Human
	for i in range(0, 3600, 9):
		if surveyor._blink_at(i / 60.0) != _old_pose(surveyor, i / 60.0):
			return _fail("The player blink timing changed")
	print("GSA_OTA_RESIDENT_BLINK_RHYTHM_PASS 5")
	if not _framing and DisplayServer.get_name() == "headless":
		return _fail("Native cadence replay requires a renderer")
	var hits := await _observe(residents)
	if not _framing:
		var walker := current_scene.get_node("Walker")
		var step_audio := walker._footsteps as AudioStreamPlayer3D
		var deadline := Time.get_ticks_msec() + 800
		while step_audio.playing and Time.get_ticks_msec() < deadline:
			OS.delay_msec(4)
			await process_frame
		if step_audio.playing:
			return _fail("The last walking step never finished mixing")
		var idle_until := Time.get_ticks_msec() + maxi(40, ceili(AudioServer.get_output_latency() * 2000.0))
		while Time.get_ticks_msec() < idle_until:
			OS.delay_msec(4)
			await process_frame
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _framing:
		await RenderingServer.frame_post_draw
		await process_frame
	if hits < 1:
		return _fail("No changed blink was visible in the ordinary walking route")
	print("GSA_OTA_RESIDENT_BLINK_FRAMING_PASS 1" if _framing else "GSA_OTA_RESIDENT_BLINK_NATIVE_PASS 1")
	quit.call_deferred(0)


func _validate_cadence(model: Human) -> bool:
	var initial: float = Human.FIRST_BLINK[model.face_id]
	var spacing: float = Human.BLINK_SPACING[model.face_id]
	var ratio: Array = Human.RESIDENT_BLINK_PHASES[model.face_id]
	if absf(ratio[1] - 2.0) < 0.10 or ratio[0] < 0.8 or ratio[1] <= ratio[0] or ratio[2] >= 4.0:
		return false
	for index in [0.0, float(ratio[0]), float(ratio[1]), float(ratio[2]), 4.0, float(ratio[0]) + 4.0, float(ratio[1]) + 4.0]:
		var start := initial + spacing * float(index)
		if not is_equal_approx(model._blink_at(start + 0.074), 1.0) or model._blink_at(start + 0.03) <= 0.05 				or not is_zero_approx(model._blink_at(start + 0.235)):
			return false
	return is_zero_approx(model._blink_at(initial + spacing * 2.0 + 0.074))


func _old_pose(model: Human, seconds: float) -> float:
	var time := fposmod(seconds - Human.FIRST_BLINK[model.face_id], Human.BLINK_SPACING[model.face_id])
	if time < 0.066:
		return smoothstep(0.0, 0.066, time)
	if time <= 0.082:
		return 1.0
	return 1.0 - smoothstep(0.082, 0.198, time)


func _observe(residents: Node) -> int:
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var camera := root.get_camera_3d()
	RenderingServer.render_loop_enabled = false
	var tick := 0
	var accepted := false
	for row: Array in ROUTE:
		if row[0] != 0:
			_key(row[0], true)
		for i in row[1]:
			await physics_frame
			tick += 1
			for resident in residents.get_children():
				var model := resident.get_node("StreetHuman") as Human
				var current := model._blink_closure
				var stock := _old_pose(model, model._blink_clock)
				if not walker.is_on_floor():
					continue
				var feet := model.to_global(Vector3(0, 0.04, 0))
				var head := model.to_global(Vector3(0, 1.72, 0))
				var depth := -(camera.global_transform.affine_inverse() * feet).z
				var aim := -model._head_pivot.global_basis.z
				if depth < 3.0 or depth > 7.5 or aim.dot(head.direction_to(camera.global_position)) < 0.48 						or not _readable(walker, camera, feet, head, depth):
					continue
				var crop := Rect2()
				for x: float in [-0.09, 0.09]:
					for y: float in [0.052, 0.135]:
						for z: float in [-0.104, -0.054]:
							var p := camera.unproject_position(model._head_pivot.to_global(Vector3(x,y,z)))
							crop = Rect2(p, Vector2.ONE) if crop == Rect2() else crop.expand(p)
				if crop.size.x < 9.0 or crop.size.y < 5.0 or not root.get_visible_rect().grow(-10).encloses(crop):
					continue
				if absf(current - stock) < 0.74:
					continue
				if _framing:
					print("GSA_OTA_RESIDENT_BLINK_FRAME ", JSON.stringify([tick, model.face_id, depth, current, stock, str(crop)]))
					accepted = true
				else:
					accepted = _compare(model, current, stock, Rect2i(crop.grow(3)), [tick, model.face_id, depth])
				if accepted:
					break
			if accepted:
				break
		if row[0] != 0:
			_key(row[0], false)
		if accepted:
			break
	return int(accepted)


func _compare(model: Human, current: float, stock: float, crop: Rect2i, info: Array) -> bool:
	model._pose_eyelids(stock)
	var a := _pixels()
	model._pose_eyelids(current)
	var b := _pixels()
	model._pose_eyelids(stock)
	var aa := _pixels()
	model._pose_eyelids(current)
	if a.is_empty() or b.size() != a.size() or a != aa:
		return false
	var delta := 0
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var off := i * channels
		if a[off] == b[off] and a[off + 1] == b[off + 1] and a[off + 2] == b[off + 2]:
			continue
		if not crop.has_point(Vector2i(i % VIEW.x, i / VIEW.x)):
			return false
		delta += 1
	if delta >= 4:
		print("GSA_OTA_RESIDENT_BLINK_RASTER ", JSON.stringify(info + [delta, 0]))
	return delta >= 4


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var frame := root.get_texture().get_image()
	return frame.get_data() if frame != null and frame.get_size() == VIEW else PackedByteArray()
