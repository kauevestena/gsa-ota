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
	await _drive(KEY_D, 95)
	await _tap(KEY_SPACE)
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	if not desk.visible or desk._records != expected.records:
		return _fail("The Office did not show the verified batch")
	var can_split := Store._can_split_gallery_decode()
	var exact := [[],[]]
	var elapsed := [[[],[]],[[],[]]]
	var initial_png: PackedByteArray = expected.records[0].png
	for mode in [0,1,1,0,1,0,0,1,0,1,1,0]:
		desk._private_hybrid_enabled = mode == 1
		await _tap(KEY_K)
		if not desk.get_node("InputTray").visible:
			return _fail("Normal K did not open the verified tray")
		elapsed[mode][0].append(desk._private_page_usec)
		if not _same_or_record(_page(desk, 4), exact, 0):
			return _fail("First-page thumbnail membership or bytes changed")
		await _tap(KEY_DOWN)
		await _tap(KEY_DOWN)
		elapsed[mode][1].append(desk._private_page_usec)
		if not _same_or_record(_page(desk, 3), exact, 1):
			return _fail("Second-page thumbnail membership or bytes changed")
		await _tap(KEY_K)
		if desk.get_node("InputTray").visible:
			return _fail("Normal K did not close the verified tray")
	if desk._private_hybrid_calls != (12 if can_split else 0):
		return _fail("Affinity gate did not select the expected hybrid path")
	print("GSA_OTA_TRAY_HYBRID_ACTUAL ", JSON.stringify([can_split, desk._private_hybrid_calls, elapsed]))

	desk._private_hybrid_enabled = true
	await _tap(KEY_M)
	await _tap(KEY_ENTER)
	await _tap(KEY_RIGHT)
	await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)
	await _tap(KEY_V)
	await _tap(KEY_M)
	if desk._mask_draft.is_empty():
		return _fail("Mask draft could not be kept on the real protected capture")
	var before: int = desk._private_hybrid_calls
	await _tap(KEY_K)
	var draft := _page(desk, 4)
	if draft.size() != 4 or draft[0][1] == exact[0][0][1] or draft[0][0].find("MASK DRAFT") < 0 \
			or draft.slice(1) != exact[0].slice(1) or desk._private_hybrid_calls != before:
		return _fail("The draft must use the unchanged scheduling path; neighboring tiles stay exact")
	await _tap(KEY_K)
	await _tap(KEY_BACKSPACE)
	await _tap(KEY_K)
	if not _same_or_record(_page(desk, 4), exact, 0) or desk._records != expected.records \
			or desk._records[0].png != initial_png:
		return _fail("Clearing the draft must restore raw thumbnails and original bytes")
	print("GSA_OTA_TRAY_HYBRID_EXACT_PASS 7")
	quit()


func _page(desk: Control, count: int) -> Array:
	var result := []
	var area: Control = desk.get_node("InputTray/Tiles")
	for i in count:
		var tile: Control = area.get_child(i)
		var picture: TextureRect = tile.get_node("Image")
		if not tile.visible or picture.texture == null:
			return []
		result.append([tile.get_node("Caption").text, picture.texture.get_image().get_data()])
	return result


func _same_or_record(rows: Array, receipt: Array, page: int) -> bool:
	if rows.is_empty():
		return false
	if receipt[page].is_empty():
		receipt[page] = rows
	return receipt[page] == rows
