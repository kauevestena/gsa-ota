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
	for location in range(13, 20):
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
		await _tap(KEY_C)
		var preview: Control = current_scene.get_node("HUD/PhotoPreview")
		for tick in 55:
			if preview.visible:
				break
			await process_frame
		if not preview.visible:
			return _fail("Shutter failed at facade %d: %s; %s" % [location + 1, cart.position,
				current_scene.get_node("HUD/Status").text])
		var row: Dictionary = current_scene.camera_observation_at(ids.size())
		if row.is_empty() or ids.has(row.metadata.png_sha256) \
				or row.metadata.intended_frontage != Route.FRONTAGES[location][0]:
			return _fail("Wrong or repeated real capture at facade %d" % (location + 1))
		ids[row.metadata.png_sha256] = true
		await _tap(KEY_ESCAPE)
		await physics_frame
	await _tap(KEY_U)
	var expected := Store.load_slot(1, Store.VAULT, true)
	if expected.status != "verified" or expected.records.size() != 7:
		return _fail("The real protected copy lacks the seven inputs")
	var wanted := expected.first_image.get_data() as PackedByteArray
	await _drive(KEY_D, 95)
	await _timed_key("cold opening", KEY_SPACE)
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	if not desk.visible or desk._records != expected.records or desk._visible_pixels.get_data() != wanted:
		return _fail("Physical Office did not show the verified original")
	await _timed_key("cold geometry", KEY_J)
	if not desk.get_node("ReviewStatus/Digest").text.contains(expected.digest):
		return _fail("Review no longer identifies this protected batch")
	await _tap(KEY_J)
	await _timed_key("warm geometry", KEY_J)
	await _tap(KEY_J)
	await _timed_key("cold tray first page", KEY_K)
	if not desk.get_node("InputTray").visible:
		return _fail("The real tray was not opened")
	for count in range(1, 7):
		await _timed_key("tray right %d" % count, KEY_RIGHT)
	for count in range(1, 7):
		await _timed_key("tray left %d" % count, KEY_LEFT)
	await _tap(KEY_K)
	await _timed_key("cold photo 2", KEY_RIGHT)
	await _timed_key("warm photo 1", KEY_LEFT)
	await _timed_key("cold RGB", KEY_I)
	await _tap(KEY_I)
	await _timed_key("warm RGB", KEY_I)
	await _tap(KEY_I)
	if desk._records != expected.records or desk._visible_pixels.get_data() != wanted:
		return _fail("Attribution changed verified custody or the selected raw RGB")
	print("GSA_OTA_OFFICE_ATTR_PASS 7")
	quit()


func _timed_key(label: String, key: Key) -> void:
	print("GSA_OTA_OFFICE_ATTR_BEGIN ", label)
	var before := Time.get_ticks_usec()
	await _tap(key)
	print("GSA_OTA_OFFICE_ATTR_KEY ", label, " ", Time.get_ticks_usec() - before)
