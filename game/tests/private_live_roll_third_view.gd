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
	var still_frames := []
	var wanted := []
	for i in 7:
		var row: Dictionary = current_scene.camera_observation_at(i)
		var decoded := Image.new()
		if decoded.load_png_from_buffer(row.png) != OK:
			return _fail("Missing real captured pixels")
		decoded.convert(Image.FORMAT_RGBA8)
		wanted.append(decoded.get_data())
		still_frames.append(row)
	await _tap(KEY_U)
	var before := Store.load_slot(1, Store.VAULT, true)
	if before.status != "verified" or before.records != still_frames:
		return _fail("Original custody check failed")
	var outcomes := []
	var cases := [KEY_LEFT, KEY_LEFT, KEY_RIGHT, KEY_RIGHT, KEY_LEFT, KEY_LEFT,
		KEY_RIGHT, KEY_RIGHT, KEY_LEFT, KEY_LEFT, KEY_RIGHT, KEY_RIGHT]
	var originals := []
	for mode: int in [0, 1, 1, 0, 1, 0, 0, 1]:
		current_scene._private_third_view = mode != 0
		await _tap(KEY_R)
		var index := 6
		var times := []
		var rendered_ticks := []
		var hits := 0
		for k in cases.size():
			var key: Key = cases[k]
			index += -1 if key == KEY_LEFT else 1
			current_scene._private_preview_us = -1
			await RenderingServer.frame_post_draw
			var began := Time.get_ticks_usec()
			_key(key, true)
			var reached := 0
			for frame in 4:
				await RenderingServer.frame_post_draw
				reached += 1
				if current_scene._viewing == index:
					break
			var presented_us := Time.get_ticks_usec() - began
			_key(key, false)
			await process_frame
			rendered_ticks.append([reached, presented_us])
			var elapsed: int = current_scene._private_preview_us
			var panel: ColorRect = current_scene.get_node("HUD/PhotoPreview")
			var texture: Texture2D = panel.get_node("Image").texture
			if not panel.visible or current_scene._viewing != index or elapsed <= 0 or texture == null:
				return _fail("The requested keyboard photo did not open")
			times.append(elapsed)
			hits += int(current_scene._private_older_hit)
			var image := texture.get_image()
			image.convert(Image.FORMAT_RGBA8)
			if image.get_data() != wanted[index]:
				return _fail("Wrong immutable photo pixels")
			var labels := []
			for node in ["Heading", "Calibration", "Ordinal", "FrameCandidates", "VisibleFacades", "Footer"]:
				labels.append(panel.get_node(node).text)
			if outcomes.is_empty():
				originals.append(labels)
			elif originals[k] != labels:
				return _fail("Field card changes while revisiting the same photo")
		if (mode == 0 and hits != 0) or (mode == 1 and hits < 4):
			return _fail("The expected stock and third-view paths were not exercised")
		await _tap(KEY_ESCAPE)
		if current_scene._older_preview_texture != null or current_scene._prior_preview_texture != null:
			return _fail("Closing the preview retained transient cache")
		outcomes.append([mode, hits, times, rendered_ticks])
	var after := Store.load_slot(1, Store.VAULT, true)
	if after.status != "verified" or after.digest != before.digest or after.records != before.records:
		return _fail("In-memory photo navigation changed the protected copy")
	print("GSA_PRIVATE_LIVE_ROLL_THIRD_VIEW_COST ", JSON.stringify(outcomes))
	print("GSA_PRIVATE_LIVE_ROLL_THIRD_VIEW_PASS 96")
	quit()
