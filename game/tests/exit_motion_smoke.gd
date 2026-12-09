extends SceneTree
## Follow the surveyor from the driver's pose back to ordinary controls.

const Car = preload("res://street/survey_car.gd")
const Walker = preload("res://street/walker.gd")
const BoardingWait = preload("res://tests/boarding_wait.gd")
const STILLS := [0.30, 0.65, 1.23]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for fallback in [false, true]:
		if not await _check(fallback):
			return
	print("GSA_OTA_CONTINUOUS_EXIT_PASS")
	quit()


func _check(fallback: bool) -> bool:
	change_scene_to_file("res://street/street.tscn")
	await scene_changed
	var car: Car = current_scene.get_node("SurveyCar")
	var walker: Walker = current_scene.get_node("Walker")
	var camera: Camera3D = current_scene.get_node("Camera")
	await _hold(5)
	await _tap()
	if not await BoardingWait.until_seated(self, car):
		return _fail("Could not start stopped-exit check")
	await _hold(45)
	if fallback:
		var left := _post(car, -1.0)
		var right := _post(car, 1.0)
		await _hold(4)
		await _tap()
		var hint: Label = current_scene.get_node("HUD/Driving")
		if not car.occupied or walker.visible or not car._driver.visible or 				not hint.text.begins_with("Both doors"):
			return _fail("Both blocked doors should leave the surveyor seated")
		right.queue_free()
		await _hold(4)
		if not is_instance_valid(left):
			return _fail("Expected left door to remain blocked")
		print("GSA_OTA_EXIT_BOTH_DOORS_BLOCKED_PASS")
	var side := 1 if fallback else 0
	var opened := car._front_doors[side]
	var closed := car._front_doors[1 - side]
	var previous := car._driver._head_pivot.global_position
	var previous_camera := camera.global_position
	var previous_frame := Engine.get_physics_frames()
	var handoff := INF
	var head_step := 0.0
	var camera_step := 0.0
	var swing := 0.0
	var roof := INF
	var sill := INF
	var exit_started := false
	var released := false
	var save_next := 0
	var close_ticks := 0
	var stood: Array[Transform3D] = []
	var output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	_key(KEY_E, true)
	for tick in 145:
		await physics_frame
		var frame := Engine.get_physics_frames()
		if tick == 3:
			_key(KEY_E, false)
		if walker.visible == car._driver.visible or absf(closed.rotation.y) > 0.00001:
			return _fail("Two surveyors visible or wrong exit door opened")
		var model := car._driver if car.occupied else walker._avatar
		var head := model._head_pivot.global_position
		var elapsed := maxi(1, frame - previous_frame)
		if not car.occupied and is_inf(handoff):
			handoff = head.distance_to(previous)
		head_step = maxf(head_step, head.distance_to(previous) / float(elapsed))
		camera_step = maxf(camera_step, camera.global_position.distance_to(previous_camera) / float(elapsed))
		previous = head
		previous_camera = camera.global_position
		previous_frame = frame
		swing = maxf(swing, absf(opened.rotation.y))
		if current_scene.get("_exiting_car"):
			exit_started = true
			var phase: float = current_scene.get("_boarding_seconds")
			if phase >= 1.26:
				if stood.is_empty():
					for ankle in model._ankles:
						stood.append(ankle.global_transform)
				for i in 2:
					if model._ankles[i].global_position.distance_to(stood[i].origin) > 0.00002:
						return _fail("A planted foot moved before the exit door latched")
				if phase >= 1.36 and phase <= 1.43:
					if model._body.rotation.x < 0.08:
						return _fail("The planted surveyor froze while the exit door closed")
					close_ticks += 1
			if walker.is_physics_processing() or walker.collision_layer != 0 or absf(car.speed) > 0.001:
				return _fail("Exit released controls before landing")
			var hat := model._head_pivot.get_node("Headwear")
			for mesh: MeshInstance3D in hat.find_children("*", "MeshInstance3D", true, false):
				for vertex in mesh.mesh.get_faces():
					var v := car.to_local(mesh.to_global(vertex))
					if absf(v.x) < 0.62 and v.z > -0.62 and v.z < 1.12:
						roof = minf(roof, 0.6985 - v.y)
			for shoe: MeshInstance3D in model.find_children("StreetShoe", "MeshInstance3D", true, false):
				for vertex in shoe.mesh.get_faces():
					var v := car.to_local(shoe.to_global(vertex))
					if absf(v.x) > 0.76 and absf(v.x) < 0.88 and v.z > -0.78 and v.z < 0.22:
						sill = minf(sill, v.y + 0.208)
			if not output.is_empty() and save_next < STILLS.size() and phase >= STILLS[save_next]:
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				if image == null or image.save_png(output.path_join("exit-%d-%d.png" % [side, save_next])) != OK:
					return _fail("Could not preserve exit view")
				save_next += 1
		elif exit_started and not released:
			released = true
			if not walker.is_physics_processing() or walker.collision_layer != 1 or 					absf(opened.rotation.y) > 0.00001:
				return _fail("Walking controls returned before the door was shut")
	if close_ticks < 3:
		return _fail("Too few live closing-balance samples")
	print("GSA_OTA_EXIT_DOOR_BALANCE_PASS side %d over %d ticks" % [side, close_ticks])
	# Check the camera for a few more rendered/physics ticks after handback.
	print("Exit side %d: %.3f mm switch; %.2f mm/tick head, %.2f mm/tick camera; %.1f° swing; roof %.2f mm, sill %.2f mm." %
		[side, handoff * 1000, head_step * 1000, camera_step * 1000, rad_to_deg(swing), roof * 1000, sill * 1000])
	if not released or car.occupied or handoff > 0.004 or head_step > 0.10 or 			camera_step > 0.27 or swing < deg_to_rad(63.5) or roof < 0.003 or sill < 0.003:
		return _fail("Exit exceeded head, camera or clearance bounds")
	return true


func _post(car: Car, side: float) -> StaticBody3D:
	var post := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.025, 1.1, 0.025)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	post.add_child(collider)
	current_scene.add_child(post)
	post.global_position = car.to_global(Vector3(side * 1.21, 0.22, -0.03))
	return post


func _tap() -> void:
	_key(KEY_E, true)
	await _hold(3)
	_key(KEY_E, false)


func _hold(ticks: int) -> void:
	for tick in ticks:
		await physics_frame


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false
