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
		var exposures := 2 if i == 0 else 1
		for _shot in exposures:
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
		if entry.status != "verified" or entry.records.size() != exposures:
			return _fail("Expected separate verified packets")
		sources.append(entry)
		if i == 0:
			await _tap(KEY_ESCAPE)
			if not await _wait_for(BRIEFING):
				return _fail("Could not re-enter a separate Scout session")
	var p0: Dictionary = sources[0].records[0].metadata
	var p1: Dictionary = sources[1].records[0].metadata
	var retake: Dictionary = sources[0].records[1].metadata
	if p0.capture_id == retake.capture_id or p0.pose != retake.pose or p0.intrinsics_px != retake.intrinsics_px:
		return _fail("Retakes must have separate IDs and exactly matching geometry")
	if sources[0].digest == sources[1].digest or p0.capture_id != p1.capture_id or p0.pose == p1.pose:
		return _fail("Witness must include equal IDs across different verified poses")
	var unavailable := ProjectSettings.globalize_path(Store.VAULT).path_join("batch-03")
	if DirAccess.make_dir_absolute(unavailable) != OK:
		return _fail("Could not prepare a disposable unreadable packet")
	await _drive(KEY_D, 290)
	await _tap(KEY_SPACE)
	await _tap(KEY_J)
	var report: Control = current_scene.get_node("HUD/CustodyView/ReviewStatus")
	if not report.visible or not report.get_node("Digest").text.contains(sources[1].digest):
		return _fail("Missing Office review of the latest packet")
	var tilted: String = report.get_node("Geometry").text
	if report.get_node("Unseen").text != "Not visible in this selection: 01–19" \
			or report.get_node("Unframed").text != "Visible but no complete cells: 20":
		return _fail("A visible but unframed facade must not appear in the unseen list")
	await _tap(KEY_UP)
	if not report.get_node("Digest").text.contains(sources[0].digest):
		return _fail("Office did not open the older verified packet")
	var level: String = report.get_node("Geometry").text
	var by_pose: Dictionary = current_scene._review_geometry_by_lens_pose
	var by_photo: Dictionary = current_scene._review_geometry_by_id
	if by_pose.size() != 1 or by_photo.size() != 2 			or by_photo[p0.capture_id].receipt.capture_id != p0.capture_id 			or by_photo[retake.capture_id].receipt.capture_id != retake.capture_id:
		return _fail("Geometry should be shared without replacing the protected photo identities")
	if report.get_node("Unseen").text != "Not visible in this selection: 01–19" \
			or report.get_node("Unframed").text != "Visible but no complete cells: none":
		return _fail("A photo with four cells should remove the framing hint, not unseen neighbors")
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
	if report.get_node("Unseen").text != "Not visible in this selection: 01–20" \
			or report.get_node("Unframed").text != "Visible but no complete cells: none":
		return _fail("An empty selection should mark all twenty facades unseen")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_S)
	await _tap(KEY_J)
	if report.get_node("Geometry").text != tilted:
		return _fail("Returning selection changed the geometry")
	for i in range(2):
		if Store.load_slot(i+1) != sources[i]:
			return _fail("Geometry caching altered protected bytes")
	var shot_path := OS.get_environment("GSA_OFFICE_GAPS")
	if not shot_path.is_empty():
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(shot_path) == OK)
	await _tap(KEY_DOWN)
	if not report.get_node("Source").text.contains("Unreadable") or not report.get_node("Geometry").text.is_empty() \
			or not report.get_node("Unseen").text.is_empty() or not report.get_node("Unframed").text.is_empty():
		return _fail("An unavailable copy retained the previous framing hints")
	await _tap(KEY_UP)
	if report.get_node("Geometry").text != tilted or not report.get_node("Unframed").text.ends_with("20"):
		return _fail("A return to verified data did not restore that copy’s suggestions")
	print("GSA_OTA_HIST01_OFFICE_RETAKE_GEOMETRY_PASS")
	print("GSA_OTA_HIST01_OFFICE_CACHE_BATCH_SCOPE_PASS")
	print("GSA_OTA_HIST01_OFFICE_RETAKE_GAPS_PASS")
	quit()
