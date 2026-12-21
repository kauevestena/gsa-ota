extends "res://tests/hist_01_office_approach_smoke.gd"
const Route := preload("res://campaign/hist_01_frontages.gd")


func _run() -> void:
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(Store.VAULT)):
		return _fail("Start with an isolated clean photo vault")
	change_scene_to_file(TITLE)
	if not await _wait_for(TITLE):
		return _fail("Title missing")
	for i in 3:
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		return _fail("Story keyboard entry failed")
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		return _fail("Scout keyboard entry failed")
	var cart: Node3D = current_scene.get_node("Cart")
	var cohorts := []
	var ids := {}
	var sizes := []
	for location in Route.FRONTAGES.size():
		var target := Route.local_position(Route.FRONTAGES[location])
		Engine.time_scale = 12.0
		RenderingServer.render_loop_enabled = false
		_key(KEY_D, true)
		for tick in 300:
			if absf(target.x - cart.position.x) < 0.80:
				break
			await physics_frame
		_key(KEY_D, false)
		await physics_frame
		Engine.time_scale = 1.0
		RenderingServer.render_loop_enabled = true
		await physics_frame
		if absf(target.x - cart.position.x) >= 0.80:
			return _fail("Could not reach normal capture location %d" % location)
		await _tap(KEY_C)
		var panel: Control = current_scene.get_node("HUD/PhotoPreview")
		for tick in 70:
			if panel.visible:
				break
			await process_frame
		if not panel.visible:
			return _fail("No raw preview at frontage %d" % location)
		var snap: Dictionary = current_scene.camera_observation_at(location)
		if snap.is_empty() or snap.metadata.intended_frontage != Route.FRONTAGES[location][0] \
				or ids.has(snap.metadata.png_sha256) or snap.png.is_empty():
			return _fail("Capture did not represent a distinct normal site %d" % location)
		ids[snap.metadata.png_sha256] = true
		sizes.append(snap.png.size())
		await _tap(KEY_ESCAPE)
		if location == 8 or location == 19:
			await _tap(KEY_U)
			var protected_copy := Store.load_slot(cohorts.size() + 1)
			if protected_copy.status != "verified" or protected_copy.records.size() != location + 1:
				return _fail("Ordinary U did not protect the expected copy")
			cohorts.append(protected_copy)
	if cohorts.size() != 2 or cohorts[0].digest == cohorts[1].digest:
		return _fail("Need separate verified copies")
	for i in cohorts[0].records.size():
		if cohorts[0].records[i] != cohorts[1].records[i]:
			return _fail("Append-only capture changed the first protected inputs")
	var view := current_scene.get_node("HUD/CustodyView")
	var memo: RefCounted = view._decode_memo
	await _tap(KEY_O)
	if not view.visible or view._digest != cohorts[1].digest:
		return _fail("Could not open the newest protected copy")
	await _tap(KEY_UP)
	if view._digest != cohorts[0].digest or view._records != cohorts[0].records:
		return _fail("Could not open the original protected copy")
	await _tap(KEY_DOWN)
	if view._digest != cohorts[1].digest or view._records != cohorts[1].records:
		return _fail("Repeat switch changed the second protected copy")
	var both: bool = memo._for_copy(cohorts[0].digest, 9).size() == 9 and memo._for_copy(cohorts[1].digest, 20).size() == 20
	print("GSA_PRIVATE_RENDERED_COPY_BUDGET ", JSON.stringify([sizes, memo._current_size, memo._earlier_size,
		Store.GalleryDecodeMemo.LIMIT, both]))
	await _tap(KEY_O)
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BRIEFING):
		return _fail("Normal Scout teardown failed")
	await process_frame
	print("GSA_PRIVATE_RENDERED_COPY_BUDGET_PASS 20")
	quit()
