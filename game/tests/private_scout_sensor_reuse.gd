extends "res://tests/hist_01_office_approach_smoke.gd"
const Route = preload("res://campaign/hist_01_frontages.gd")


func _run() -> void:
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		return _fail("No normal title")
	for i in 3:
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		return _fail("No native Story briefing")
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		return _fail("No native Scout")
	var cart: Node3D = current_scene.get_node("Cart")
	var ids := {}
	var total := 0
	var prior_pose := {}
	var last_trigger := -1
	for location in range(13, 19):
		var target := Route.local_position(Route.FRONTAGES[location])
		Engine.time_scale = 12.0
		RenderingServer.render_loop_enabled = false
		_key(KEY_D, true)
		for tick in 300:
			if absf(target.x - cart.position.x) < 0.75:
				break
			await physics_frame
		_key(KEY_D, false)
		await physics_frame
		Engine.time_scale = 1.0
		RenderingServer.render_loop_enabled = true
		await physics_frame
		await process_frame
		if absf(target.x - cart.position.x) >= 0.75:
			return _fail("Could not reach facade %d: %s" % [location + 1, cart.position])

		var baseline: Dictionary = {}
		var receipt: Dictionary = {}
		var order := [true, false, true, true, false] if location == 13 \
			else ([false, true, true, false] if location % 2 == 1 else [true, false, false, true])
		for use_lease: bool in order:
			current_scene._private_use_sensor_lease = use_lease
			await _tap(KEY_C)
			var preview: Control = current_scene.get_node("HUD/PhotoPreview")
			for tick in 55:
				if preview.visible:
					break
				await process_frame
			if not preview.visible:
				return _fail("Shutter failed at the real frontage")
			var row: Dictionary = current_scene.camera_observation_at(total)
			var fact: Dictionary = current_scene.photo_support_at(total)
			if row.is_empty() or fact.is_empty() or ids.has(row.metadata.capture_id) \
					or row.metadata.intended_frontage != Route.FRONTAGES[location][0]:
				return _fail("Wrong capture, receipt, or identity")
			var trigger: int = row.metadata.trigger_monotonic_usec
			if trigger <= last_trigger:
				return _fail("Each shutter press must have its own timestamp")
			last_trigger = trigger
			ids[row.metadata.capture_id] = true
			var meta: Dictionary = row.metadata.duplicate()
			meta.erase("capture_id")
			meta.erase("trigger_monotonic_usec")
			fact.erase("capture_id")
			if baseline.is_empty():
				if not prior_pose.is_empty() and (meta.pose == prior_pose.pose or row.png == prior_pose.png):
					return _fail("A moved sightline retained a stale photo")
				baseline = {"meta": meta, "png": row.png}
				receipt = fact
				prior_pose = {"pose": meta.pose, "png": row.png}
			elif meta != baseline.meta or row.png != baseline.png or fact != receipt:
				return _fail("Pixel bytes, optics, or framing changed at the same viewpoint")
			total += 1
			await _tap(KEY_ESCAPE)
			await physics_frame
		if not is_instance_valid(current_scene._private_sensor) \
				or current_scene._private_sensor.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			return _fail("A reusable sensor rendered between shutter presses")
	if total != 25:
		return _fail("Incomplete interleaved fixture")
	var expiry: Timer = current_scene._private_sensor_expiry
	expiry.start(0.1)
	for i in 90:
		if not is_instance_valid(current_scene._private_sensor):
			break
		await process_frame
	if is_instance_valid(current_scene._private_sensor):
		return _fail("Idle sensor did not expire")
	await _tap(KEY_U)
	var expected := Store.load_slot(1, Store.VAULT, true)
	if expected.status != "verified" or expected.records.size() != total:
		return _fail("The protected copy lost real observation records")
	await _drive(KEY_D, 119)
	await _tap(KEY_SPACE)
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	if not desk.visible or desk._records != expected.records:
		return _fail("The real Office did not open the verified comparison")
	await _tap(KEY_J)
	if not desk.get_node("ReviewStatus/Geometry").text.begins_with("Geometry only:"):
		return _fail("Office review stopped recognizing the protected set")
	print("GSA_PRIVATE_SCOUT_SENSOR_SCOPE_PASS 25")
	quit()
