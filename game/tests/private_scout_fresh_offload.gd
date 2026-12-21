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

		if ids.size() >= 6 and not await _timed_protection(ids.size()):
			return
	print("GSA_PRIVATE_SCOUT_FRESH_OFFLOAD_PASS 16")
	quit()


func _timed_protection(size: int) -> bool:
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	var expected := []
	for i in size:
		expected.append(current_scene.camera_observation_at(i))
	var costs := [[], []]
	var duplicates := [[], []]
	var offset := 0
	var fingerprint := ""
	for mode: int in [0, 1, 1, 0, 1, 0, 0, 1]:
		offset += 1
		var path := "user://private-fresh-offload-%d-%d" % [size, offset]
		desk._private_offload_vault = path
		desk._decode_memo.clear()
		Store._private_early_field_workers = mode != 0
		current_scene._private_offload_usec = -1
		await _tap(KEY_U)
		var elapsed: int = current_scene._private_offload_usec
		var status: Label = current_scene.get_node("HUD/Status")
		if elapsed <= 0 or not status.text.begins_with("Verified local copy 01"):
			_fail("A cold offload did not commit via normal U")
			return false
		costs[mode].append(elapsed)
		var verified := Store.load_slot(1, path, true)
		if verified.status != "verified" or verified.records != expected or Store.slots(path) != [1] \
				or (not fingerprint.is_empty() and verified.digest != fingerprint):
			_fail("The CPU threshold changed the protected archive")
			return false
		fingerprint = verified.digest
		current_scene._private_offload_usec = -1
		await _tap(KEY_U)
		if current_scene._private_offload_usec <= 0 or not status.text.begins_with("Matching local copy 01"):
			_fail("The prior exact-byte offload retry path was not preserved")
			return false
		duplicates[mode].append(current_scene._private_offload_usec)
	desk._private_offload_vault = Store.VAULT
	print("GSA_PRIVATE_SCOUT_FRESH_OFFLOAD_COST ", JSON.stringify([size, costs, duplicates]))
	return true
