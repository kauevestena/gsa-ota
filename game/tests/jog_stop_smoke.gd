extends SceneTree
## Run to idle with the production keyboard, floor and third-person camera.
const Walker = preload("res://street/walker.gd")
const SOLE_TOLERANCE := 0.013
const STOP_SAMPLES := 32
var _capture := OS.get_environment("GSA_OTA_STREET_CAPTURE")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	var camera := root.get_camera_3d()
	if DisplayServer.get_name() == "headless":
		_capture = ""
	var worst := 0.0
	for keys: Array in [[KEY_W], [KEY_S, KEY_D]]:
		var ticks := range(30, 52, 2) if _capture.is_empty() else [36, 42]
		for run_ticks: int in ticks:
			var drift := await _stop(walker, camera, keys, run_ticks)
			if drift < 0.0:
				quit(1)
				return
			worst = maxf(worst, drift)
	for release_ticks: int in [3, 6, 10, 14]:
		for keys: Array in [[KEY_W], [KEY_D], [KEY_S]]:
			if not await _restart(walker, keys, release_ticks):
				quit(1)
				return
	print("Worst grounded shoe drift: %.2f mm/tick." % (worst * 1000.0))
	if worst > 0.008:
		push_error("Jog release drags a grounded shoe rather than stepping to rest")
		quit(1)
		return
	print("GSA_OTA_PLANTED_JOG_STOP_PASS")
	print("GSA_OTA_JOG_BRAKE_POSE_PASS")
	quit()


func _ready_to_run(walker: Walker) -> void:
	walker.global_position = Vector3(-24.0, 0.902, 10.0)
	walker.velocity = Vector3.ZERO
	walker._stride = 0.0
	for tick in 32:
		await physics_frame


func _stop(walker: Walker, camera: Camera3D, keys: Array, run_ticks: int) -> float:
	await _ready_to_run(walker)
	_press(keys, true)
	for tick in run_ticks:
		await physics_frame
	_press(keys, false)
	# Input.parse_input_event is applied by the next simulation update.
	await physics_frame
	await physics_frame
	var previous := _soles(walker)
	var previous_head := walker._avatar._head_pivot.global_position
	var start := walker.global_position
	var slide := 0.0
	var lift := 0.0
	var head_step := 0.0
	var peak_load := 0.0
	for tick in STOP_SAMPLES:
		await physics_frame
		var current := _soles(walker)
		var floor_y := walker.global_position.y + walker._avatar.position.y
		var head := walker._avatar._head_pivot.global_position
		head_step = maxf(head_step, head.distance_to(previous_head))
		peak_load = maxf(peak_load, walker._display_stop_load)
		for side in 2:
			lift = maxf(lift, current[side].y - floor_y)
			if maxf(current[side].y, previous[side].y) <= floor_y + SOLE_TOLERANCE:
				var offset: Vector3 = current[side] - previous[side]
				slide = maxf(slide, Vector2(offset.x, offset.z).length())
		if not walker.is_on_floor() or camera != root.get_camera_3d() or \
				walker.global_position.distance_to(start) > 0.002 or \
				(tick >= 29 and (absf(current[0].y - floor_y) > SOLE_TOLERANCE or \
				absf(current[1].y - floor_y) > SOLE_TOLERANCE)):
			push_error("Stop moved the collision body/camera or failed to settle both shoes")
			return -1.0
		if not _capture.is_empty() and run_ticks == 36 and tick in [0, 7, 15, 24]:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var test_angle := "straight" if keys.size() == 1 else "diagonal"
			if image.save_png(_capture.path_join("jog-stop-%s-%d.png" % [test_angle, tick])) != OK:
				push_error("Could not save the production-camera stop pose")
				return -1.0
		previous = current
		previous_head = head
	print("%s / %d ticks: %.2f mm grounded drift, %.2f mm lift, %.2f mm head step" %
		[str(keys), run_ticks, slide * 1000.0, lift * 1000.0, head_step * 1000.0])
	if peak_load < 0.80 or walker._display_stop_load != 0.0:
		push_error("The braking pose must read on the first step and release by idle")
		return -1.0
	if lift < 0.045 or head_step > 0.075:
		push_error("Stop lost the visible recovery step or popped the upper body")
		return -1.0
	return slide


func _restart(walker: Walker, keys: Array, release_ticks: int) -> bool:
	await _ready_to_run(walker)
	_press([KEY_W], true)
	for tick in 36:
		await physics_frame
	_press([KEY_W], false)
	for tick in release_ticks:
		await physics_frame
	_press(keys, true)
	var previous := walker.global_position
	var last_head := walker._avatar._head_pivot.global_position - previous
	var head_step := 0.0
	var intended := Vector3.FORWARD if keys[0] == KEY_W else (Vector3.RIGHT if keys[0] == KEY_D else Vector3.BACK)
	for tick in 5:
		await physics_frame
		var new_head := walker._avatar._head_pivot.global_position - walker.global_position
		head_step = maxf(head_step, new_head.distance_to(last_head))
		last_head = new_head
	_press(keys, false)
	# The earliest fresh key can interrupt a lifted foot. Do not conflate
	# capsule travel with the upper-body step, or relax the input checks.
	var limit := 0.064 if release_ticks == 3 else 0.039
	if head_step > limit:
		push_error("Braking added a head snap at %d ticks toward %s: %.2f mm" %
			[release_ticks, str(keys), head_step * 1000.0])
		return false
	var distance := (walker.global_position - previous).dot(intended)
	print("Restart %s: %.3f m in five ticks" % [str(keys), distance])
	if distance < 0.295 or distance > 0.377 or walker._stop_seconds >= 0.0:
		push_error("Recovery continued against fresh keyboard input")
		return false
	return true


func _soles(walker: Walker) -> Array[Vector3]:
	var samples: Array[Vector3] = []
	for ankle: Node3D in walker._avatar._ankles:
		samples.append(ankle.to_global(Vector3.DOWN * walker._avatar.SOLE_HEIGHT))
	return samples


func _press(keys: Array, down: bool) -> void:
	for code: Key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
