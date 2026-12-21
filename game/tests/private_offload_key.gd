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
	var status: Label = current_scene.get_node("HUD/Status")
	if not status.text.begins_with("Verified local copy 01"):
		return _fail("First offload did not publish")
	var expected := Store.load_slot(1, Store.VAULT, true)
	if expected.status != "verified" or expected.records.size() != 7:
		return _fail("The real protected copy lacks seven inputs")
	var costs := [[], []]
	for mode: int in [0, 1, 1, 0, 1, 0, 0, 1, 0, 1, 1, 0]:
		Store._private_repeat_memo = mode != 0
		current_scene._private_offload_usec = -1
		await _tap(KEY_U)
		var elapsed: int = current_scene._private_offload_usec
		if elapsed <= 0 or not status.text.begins_with("Matching local copy 01"):
			return _fail("Retry did not retain the matching copy")
		costs[mode].append(elapsed)
	if Store.slots() != [1]:
		return _fail("Repeat key created a second slot")
	var actual := Store.load_slot(1, Store.VAULT, true)
	if actual.status != "verified" or actual.digest != expected.digest \
			or actual.records != expected.records or actual.first_image.get_data() != expected.first_image.get_data():
		return _fail("Originally protected bytes changed")
	await _drive(KEY_D, 95)
	await _tap(KEY_SPACE)
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	if not desk.visible or desk._records != expected.records:
		return _fail("Office did not open the exact original captures")
	print("GSA_PRIVATE_OFFLOAD_KEY_COST ", JSON.stringify(costs))
	print("GSA_PRIVATE_OFFLOAD_KEY_EXACT_PASS 12")
	quit()
