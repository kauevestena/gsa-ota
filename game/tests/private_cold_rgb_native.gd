extends "res://tests/hist_01_office_approach_smoke.gd"
const Route = preload("res://campaign/hist_01_frontages.gd")
const Current = preload("res://campaign/hist_01_rgb_readout.gd")
const Stock = preload("res://tests/private_rgb_stock.gd")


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

	var images: Array[Image] = []
	var exact: Array[Dictionary] = []
	for row: Dictionary in expected.records:
		var image := Image.new()
		if image.load_png_from_buffer(row.png) != OK:
			return _fail("Could not decode the real protected capture")
		images.append(image)
		exact.append(Stock.measure(image))
	for image: Image in images:
		Current.measure(image)
	var elapsed := [[], []]
	for mode in [0,1,1,0,1,0,0,1]:
		for i in images.size():
			var orig := images[i].get_data()
			var before := Time.get_ticks_usec()
			var reading := Stock.measure(images[i]) if mode == 0 else Current.measure(images[i])
			elapsed[mode].append(Time.get_ticks_usec() - before)
			if reading != exact[i] or images[i].get_data() != orig:
				return _fail("Literal RGB codes or protected raw bytes changed")
	print("GSA_OTA_REAL_RGB_ABBA ", JSON.stringify(elapsed))
	await _drive(KEY_D, 95)
	await _tap(KEY_SPACE)
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	if not desk.visible or desk._records != expected.records:
		return _fail("The normal Office path did not show the verified batch")
	await _tap(KEY_I)
	if not desk.get_node("RGBPanel").visible or desk._measurement != exact[0]:
		return _fail("The real I key did not display exact raw RGB8")
	await _tap(KEY_I)
	await _tap(KEY_RIGHT)
	await _tap(KEY_I)
	if desk._measurement != exact[1]:
		return _fail("Second selected photo mixed RGB receipts")
	await _tap(KEY_I)
	await _tap(KEY_LEFT)
	await _tap(KEY_I)
	if desk._measurement != exact[0] or desk._records != expected.records:
		return _fail("Revisited RGB or protected bytes changed")
	print("GSA_OTA_REAL_RGB_EXACT_PASS 7")
	quit()
