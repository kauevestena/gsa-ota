extends "res://tests/hist_01_office_approach_smoke.gd"
const Sensor = preload("res://campaign/hist_01_raw_image.gd")


func _run() -> void:
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		return _fail("No normal title")
	for i in 3:
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		return _fail("No Story briefing")
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		return _fail("No Scout")
	var records := []
	for i in 4:
		var image := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
		image.fill(Color(0.11 * i, 0.5, 0.65))
		if current_scene._roll.append_render(image, Sensor.optical_pose(Vector3(i, 0, 0)),
				"facade_%02d" % (i+1), Time.get_ticks_usec()) != "captured":
			return _fail("Could not prepare synthetic immutable review images")
		records.append(current_scene.camera_observation_at(i))
	var panel: ColorRect = current_scene.get_node("HUD/PhotoPreview")
	var shown: TextureRect = panel.get_node("Image")
	await _tap(KEY_R)
	var latest := shown.texture
	await _tap(KEY_LEFT)
	var midpoint := shown.texture
	await _tap(KEY_LEFT)
	var earlier := shown.texture
	if not panel.visible or [latest, midpoint, earlier].has(null) \
			or latest == midpoint or midpoint == earlier or previous_pair() != [2, 3]:
		return _fail("The live three-image set did not record separate texture identities")
	await _tap(KEY_RIGHT)
	if shown.texture != midpoint:
		return _fail("Prior image no longer reused")
	await _tap(KEY_RIGHT)
	if shown.texture != latest or previous_pair() != [2, 1]:
		return _fail("Third image no longer reused")
	await _tap(KEY_LEFT)
	await _tap(KEY_LEFT)
	if shown.texture != earlier:
		return _fail("The earlier third visit was re-decoded")
	await _tap(KEY_P)
	await _tap(KEY_RIGHT)
	await _tap(KEY_P)
	if not current_scene.get_node("HUD/PhotoPair").visible \
			or current_scene.get_node("HUD/PhotoPair/ReferenceImage").texture != earlier \
			or current_scene.get_node("HUD/PhotoPair/CompareImage").texture != midpoint:
		return _fail("The extra slot interfered with separately pinned comparison")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	if panel.visible or current_scene._prior_preview_texture != null \
			or current_scene._older_preview_texture != null or current_scene._pair_reference_texture != null:
		return _fail("The preview kept its transient slots past closing")
	await _tap(KEY_R)
	await _tap(KEY_LEFT)
	if shown.texture == midpoint or current_scene._older_preview_texture != null:
		return _fail("A new preview incorrectly revived its prior cached textures")
	for i in 4:
		if current_scene.camera_observation_at(i) != records[i]:
			return _fail("Browsing changed original photo evidence")
	if not Store.slots().is_empty():
		return _fail("Browsing should not write a protected copy")
	print("GSA_OTA_HIST01_LIVE_THREE_VIEW_PASS 4")
	quit()


func previous_pair() -> Array:
	return [current_scene._prior_preview_index, current_scene._older_preview_index]
