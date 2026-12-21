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
	var exact: Array = [[], []]
	var initial_png: PackedByteArray = expected.records[0].png
	await _tap(KEY_K)
	exact[0] = _page(desk, 4)
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	exact[1] = _page(desk, 3)
	await _tap(KEY_K)
	await _tap(KEY_M)
	await _tap(KEY_ENTER)
	await _tap(KEY_RIGHT)
	await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)
	await _tap(KEY_V)
	await _tap(KEY_M)
	if desk._mask_draft.is_empty():
		return _fail("The real mask draft was not kept")
	var result: Array = []
	var masked_ref: Array = []
	for mode in [false, true, true, false, true, false, false, true]:
		desk._private_mask_memo = mode
		var hits_before: int = desk._private_mask_hits
		await _tap(KEY_K)
		var cold: int = desk._private_page_usec
		var masked := _page(desk, 4)
		if masked.size() != 4 or masked[0][1] == exact[0][0][1] or "MASK DRAFT" not in masked[0][0] \
				or masked.slice(1) != exact[0].slice(1):
			return _fail("Mask or neighbor tiles diverged")
		if masked_ref.is_empty():
			masked_ref = masked
		elif masked_ref != masked:
			return _fail("Cached mask no longer matches the original pixels")
		var revisit: Array[int] = []
		var same_page: Array[int] = []
		for cycle in 8:
			await _tap(KEY_DOWN)
			await _tap(KEY_DOWN)
			if desk._tray_index != 4 or desk._tray_page != 1 or _page(desk, 3) != exact[1]:
				return _fail("Second page no longer matches the raw captures")
			await _tap(KEY_UP)
			# Index 4 -> 2 crosses the page boundary. The following move
			# only changes focus, and must not overwrite the measured cost.
			revisit.append(desk._private_page_usec)
			if desk._tray_index != 2 or desk._tray_page != 0 or _page(desk, 4) != masked_ref:
				return _fail("Returning page lost the exact private draft")
			await _tap(KEY_UP)
			same_page.append(desk._private_page_usec)
			if desk._tray_index != 0 or desk._tray_page != 0:
				return _fail("The same-page control changed the page")

		if desk._private_mask_hits - hits_before != (8 if mode else 0):
			return _fail("Mask memo crossed tray session boundaries")
		await _tap(KEY_K)
		if not desk._mask_thumb.is_empty():
			return _fail("Closing the tray did not drop its private derived pixels")
		result.append([mode, cold, revisit, same_page])
	await _tap(KEY_BACKSPACE)
	await _tap(KEY_K)
	if _page(desk,4) != exact[0] or desk._records != expected.records \
			or desk._records[0].png != initial_png or not desk._mask_thumb.is_empty():
		return _fail("Clearing the draft failed to restore exact raw tiles and originals")
	print("GSA_PRIVATE_MASKED_TRAY_TRANSITION_TIMING ", JSON.stringify(result))
	print("GSA_PRIVATE_MASKED_TRAY_TRANSITION_EXACT_PASS 7")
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
