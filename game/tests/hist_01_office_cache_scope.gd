extends "res://tests/hist_01_office_approach_smoke.gd"
const CacheRoute := preload("res://campaign/hist_01_frontages.gd")


func _run() -> void:
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		return _fail("No title")
	for i in range(3):
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		return _fail("No briefing")
	var sources: Array[Dictionary] = []
	for i in range(2):
		await _tap(KEY_TAB)
		await _tap(KEY_ENTER)
		if not await _wait_for(RECON):
			return _fail("No Scout")
		var target := CacheRoute.local_position(CacheRoute.FRONTAGES[19])
		var cart: Node3D = current_scene.get_node("Cart")
		Engine.time_scale = 12.0
		RenderingServer.render_loop_enabled = false
		_key(KEY_D, true)
		for tick in range(290):
			if absf(target.x - cart.position.x) < 0.75:
				break
			await physics_frame
		_key(KEY_D, false)
		await physics_frame
		Engine.time_scale = 1.0
		RenderingServer.render_loop_enabled = true
		await physics_frame
		if absf(target.x - cart.position.x) >= 0.75:
			return _fail("Could not reach the last authored frontage")
		if i == 1:
			await _tap(KEY_T)
		await _tap(KEY_C)
		var image: Control = current_scene.get_node("HUD/PhotoPreview")
		for tick in range(15):
			if image.visible:
				break
			await process_frame
		if not image.visible:
			return _fail("Raw preview did not open")
		await _tap(KEY_ESCAPE)
		await _tap(KEY_U)
		var entry := Store.load_slot(i + 1)
		if entry.status != "verified" or entry.records.size() != 1:
			return _fail("Expected separate verified packets")
		sources.append(entry)
		if i == 0:
			await _tap(KEY_ESCAPE)
			if not await _wait_for(BRIEFING):
				return _fail("Could not re-enter a separate Scout session")
	var p0: Dictionary = sources[0].records[0].metadata
	var p1: Dictionary = sources[1].records[0].metadata
	if sources[0].digest == sources[1].digest or p0.capture_id != p1.capture_id or p0.pose == p1.pose:
		return _fail("Witness must include equal IDs across different verified poses")
	await _drive(KEY_D, 290)
	await _tap(KEY_SPACE)
	await _tap(KEY_J)
	var report: Control = current_scene.get_node("HUD/CustodyView/ReviewStatus")
	if not report.visible or not report.get_node("Digest").text.contains(sources[1].digest):
		return _fail("Missing Office review of the latest packet")
	var tilted: String = report.get_node("Geometry").text
	await _tap(KEY_UP)
	if not report.get_node("Digest").text.contains(sources[0].digest):
		return _fail("Office did not open the older verified packet")
	var level: String = report.get_node("Geometry").text
	if tilted == level or not tilted.contains("candidate cells 0") or not level.contains("candidate cells 4"):
		return _fail("Batch scope did not separate pitched and level images: %s vs %s" % [tilted,level])
	await _tap(KEY_DOWN)
	if not report.get_node("Digest").text.contains(sources[1].digest) or report.get_node("Geometry").text != tilted:
		return _fail("Reopened batch inherited another batch’s geometry")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_S)
	await _tap(KEY_J)
	if report.get_node("Geometry").text != "Geometry only: visible facades 0 · candidate cells 0":
		return _fail("Excluded photo retained cached coverage")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_S)
	await _tap(KEY_J)
	if report.get_node("Geometry").text != tilted:
		return _fail("Returning selection changed the geometry")
	for i in range(2):
		if Store.load_slot(i+1) != sources[i]:
			return _fail("Geometry caching altered protected bytes")
	print("GSA_OTA_HIST01_OFFICE_CACHE_BATCH_SCOPE_PASS")
	quit()
