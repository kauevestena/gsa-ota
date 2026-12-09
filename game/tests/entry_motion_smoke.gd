extends SceneTree
## Exercise the same E transition from both sides and the normal camera.

const Car = preload("res://street/survey_car.gd")
const Walker = preload("res://street/walker.gd")
const CAPTURES := [0.24, 0.66, 1.22, 1.72]
const LABELS := ["handle", "open", "transfer", "seat"]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for side in [1, 0]:
		if not await _verify_entry(side):
			return
	if not await _verify_blocked_door():
		return
	print("GSA_OTA_CONTINUOUS_ENTRY_PASS")
	quit()


func _verify_entry(side: int) -> bool:
	change_scene_to_file("res://street/street.tscn")
	await scene_changed
	await _hold(3)
	var car: Car = current_scene.get_node("SurveyCar")
	var walker: Walker = current_scene.get_node("Walker")
	if side == 1:
		_key(KEY_A, true)
		_key(KEY_W, true)
		await _hold(18)
		_key(KEY_A, false)
		_key(KEY_W, false)
		await _hold(28)
	else:
		# Controlled starting stance for the opposite door; trigger real E.
		walker.global_position = car.to_global(Vector3(-1.50, 0.28, 0.55))
		await _hold(5)
	var start := car.global_position
	_key(KEY_E, true)
	await _hold(2)
	_key(KEY_E, false)
	var previous := Vector3.INF
	var max_step := 0.0
	var handoff := INF
	var roof := INF
	var sill := INF
	var floor_gap := INF
	var aperture := INF
	var next_capture := 0
	var output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	var owned_door := car._front_doors[side]
	var other_door := car._front_doors[1 - side]
	var door_peak := 0.0
	var bridge_ticks := 0
	var first_hold: Array[Transform3D] = []
	for tick in 240:
		await physics_frame
		var phase: float = current_scene.get("_boarding_seconds")
		if phase < 0.0:
			continue
		if walker.visible == car._driver.visible or absf(other_door.rotation.y) > 0.00001:
			return _fail("Wrong door or more than one visible surveyor")
		if Vector2(car.global_position.x - start.x, car.global_position.z - start.z).length() > 0.001:
			return _fail("The car moved before boarding finished")
		door_peak = maxf(door_peak, absf(owned_door.rotation.y))
		if not output.is_empty() and next_capture < CAPTURES.size() and phase >= CAPTURES[next_capture]:
			await RenderingServer.frame_post_draw
			var filename := "entry-%d-%s.png" % [side, LABELS[next_capture]]
			var image := root.get_texture().get_image()
			if image == null or image.save_png(output.path_join(filename)) != OK:
				return _fail("Could not preserve entry pose " + filename)
			next_capture += 1
		var actor := car._driver if car.occupied else walker._avatar
		if phase > 0.01 and phase < 0.66:
			if first_hold.is_empty():
				for foot in actor._ankles:
					first_hold.append(foot.global_transform)
			for i in 2:
				if actor._ankles[i].global_position.distance_to(first_hold[i].origin) > 0.00002:
					return _fail("A planted entry shoe moved during the door swing")
			if phase > 0.40 and phase < 0.60:
				var free: Node3D = actor._shoulders[side]
				var rest: Transform3D = actor._shoulder_rest[side]
				if actor._body.rotation.x < 0.045 or absf(free.rotation.z - rest.basis.get_euler().z) < 0.10:
					return _fail("The body snapped back to idle while the door was still opening")
				bridge_ticks += 1
		var head := car.to_local(actor._head_pivot.global_position)
		if phase >= 0.66:
			if previous != Vector3.INF:
				max_step = maxf(max_step, head.distance_to(previous))
				if car.occupied:
					handoff = head.distance_to(previous)
			previous = head
			var hat := actor._head_pivot.get_node("Headwear")
			for piece: MeshInstance3D in hat.find_children("*", "MeshInstance3D", true, false):
				for v in piece.mesh.get_faces():
					var p := car.to_local(piece.to_global(v))
					if absf(p.x) < 0.62 and p.z > -0.62 and p.z < 1.12:
						roof = minf(roof, 0.6985 - p.y)
			for shoe: MeshInstance3D in actor.find_children("StreetShoe", "MeshInstance3D", true, false):
				for v in shoe.mesh.get_faces():
					var p := car.to_local(shoe.to_global(v))
					if absf(p.x) < 0.76:
						floor_gap = minf(floor_gap, p.y + 0.2285)
					else:
						floor_gap = minf(floor_gap, p.y + car.global_position.y)
					if absf(p.x) >= 0.76 and absf(p.x) < 0.88 and p.y > -0.25:
						sill = minf(sill, p.y + 0.208)
						aperture = minf(aperture, minf(p.z + 0.78, 0.22 - p.z))
		if car.occupied:
			break
	if bridge_ticks < 8:
		return _fail("Too few live entry counterbalance samples")
	print("GSA_OTA_ENTRY_OPENING_BALANCE_PASS side %d over %d ticks" % [side, bridge_ticks])
	print("Entry side %d: %.1f° door; %.2f mm/tick head; %.3f mm handoff; roof %.2f mm; sill %.2f mm; floor %.2f mm; aperture %.2f mm." %
		[side, rad_to_deg(door_peak), max_step * 1000, handoff * 1000, roof * 1000, sill * 1000, floor_gap * 1000, aperture * 1000])
	if not car.occupied or walker.visible or absf(owned_door.rotation.y) > 0.00001 or door_peak < deg_to_rad(63.5):
		return _fail("The keyboard transition did not occupy the car and close its door")
	if max_step <= 0.01 or max_step > 0.078 or handoff > 0.004 or roof < 0.003 or 			sill < 0.004 or floor_gap < -0.003 or aperture < -0.010:
		return _fail("The sampled head or shoe crossed the fitted cabin bounds")
	return true


func _verify_blocked_door() -> bool:
	change_scene_to_file("res://street/street.tscn")
	await scene_changed
	var car: Car = current_scene.get_node("SurveyCar")
	var walker: Walker = current_scene.get_node("Walker")
	var post := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.025, 1.1, 0.025)
	collision.shape = box
	post.add_child(collision)
	current_scene.add_child(post)
	post.global_position = car.to_global(Vector3(1.21, 0.22, -0.03))
	await _hold(5)
	_key(KEY_E, true)
	await _hold(3)
	_key(KEY_E, false)
	var hint: Label = current_scene.get_node("HUD/Driving")
	if not walker.visible or car.occupied or current_scene.get("_boarding_side") >= 0 or \
			not hint.text.begins_with("Door blocked") or not car.front_door_has_clearance(0):
		return _fail("A narrow obstruction in the swing did not block only that door")
	print("GSA_OTA_DOOR_SWEEP_BLOCKED_PASS")
	return true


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
