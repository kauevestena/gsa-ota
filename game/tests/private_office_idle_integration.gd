extends SceneTree
## Use only native simulated photos, explicit U, and the actual Office curb
## to exercise the temporary per-selection derivative boundary.
const TITLE := "res://Title.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"
const Store := preload("res://campaign/hist_01_evidence_store.gd")
const RGB := preload("res://campaign/hist_01_rgb_readout.gd")
const MASK := Rect2i(288, 148, 33, 33)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var prior_mode := OS.low_processor_usage_mode
	var prior_sleep := OS.low_processor_usage_mode_sleep_usec
	var native_idle := DisplayServer.get_name() != "headless" and Engine.get_write_movie_path().is_empty()
	if not _idle_ownership(prior_mode, prior_sleep):
		_fail("The Office idle lease altered a pre-existing owner")
		return
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		_fail("No normal title")
		return
	for i in range(3):
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _enter_cart():
		_fail("No first cart")
		return
	var first := await _capture_copy(7, 1)
	if first.is_empty():
		_fail("No first protected photo")
		return
	await _tap(KEY_ESCAPE)
	if not await _enter_cart():
		_fail("No second cart")
		return
	var second := await _capture_copy(19, 2)
	if second.is_empty() or first.digest == second.digest or first.records[0].png == second.records[0].png \
			or first.records[0].metadata.capture_id != second.records[0].metadata.capture_id:
		_fail("Need two distinct real same-display-ID references")
		return
	var first_path := Store.VAULT.path_join("batch-01/raw-%s.bin" % first.digest)
	var second_path := Store.VAULT.path_join("batch-02/raw-%s.bin" % second.digest)
	var original_files: Array = [FileAccess.get_file_as_bytes(first_path), FileAccess.get_file_as_bytes(second_path)]
	await _drive(270)
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	var raw := Image.new()
	if raw.load_png_from_buffer(second.records[0].png) != OK:
		_fail("Second source does not decode")
		return

	await _tap(KEY_SPACE)
	if OS.low_processor_usage_mode != (prior_mode or native_idle):
		_fail("Only the native full Office photo may acquire idle mode")
		return
	if not root.disable_3d:
		_fail("A fully opaque Office gallery did not suspend the covered world.")
		return
	var right := desk.offset_right
	desk.offset_right -= 28.0
	await process_frame
	if OS.low_processor_usage_mode != prior_mode or OS.low_processor_usage_mode_sleep_usec != prior_sleep:
		_fail("Narrowing a gallery must restore its original CPU behavior")
		return
	if root.disable_3d:
		_fail("A narrow gallery may not hide the partially exposed world.")
		return
	desk.offset_right = right
	await process_frame
	if OS.low_processor_usage_mode != (prior_mode or native_idle):
		_fail("A restored full Office photo must reacquire its own idle lease")
		return
	await _tap(KEY_I)
	if OS.low_processor_usage_mode != prior_mode or not desk.get_node("RGBPanel").visible:
		_fail("The live RGB inspector may not inherit the raw photo idle lease")
		return
	await _tap(KEY_I)
	if OS.low_processor_usage_mode != (prior_mode or native_idle):
		_fail("Closing RGB must return to the static photo and reacquire idle")
		return
	if not root.disable_3d:
		_fail("Restoring full gallery coverage did not reacquire the draw lease.")
		return
	if not await _measure_static_gallery(desk):
		return
	var opened_texture: Texture2D = desk.get_node("Image").texture
	var opened_pixels: Image = desk.get("_visible_pixels")
	desk._show_photo(0)
	if opened_pixels == null or opened_texture == null \
			or not is_same(desk.get_node("Image").texture, opened_texture) \
			or not is_same(desk.get("_visible_pixels"), opened_pixels):
		_fail("Revisited Office raw photo did not reuse its verified image")
		return
	if not desk.visible or not await _keep(desk, true, raw) or not await _check_raw_rgb(desk, raw, true) \
			or not await _tray(desk, raw, true):
		_fail("Office draft changed protected raw RGB or did not render the expected mask")
		return
	await _tap(KEY_ENTER)
	if desk.get_node("InputTray").visible or not _texture_matches(desk.get_node("Image"), raw):
		_fail("Enter did not return the immutable source")
		return
	await _tap(KEY_BACKSPACE)
	if not await _tray(desk, raw, false):
		_fail("Cancellation did not restore the raw thumbnail")
		return
	await _tap(KEY_K)
	if not await _keep(desk, true, raw):
		_fail("Could not keep another draft")
		return
	await _tap(KEY_S)
	if not desk.get("_mask_draft").is_empty() or not await _keep(desk, false, raw):
		_fail("Excluded input kept a draft or allowed a new one")
		return
	await _tap(KEY_S)
	if not await _tray(desk, raw, false):
		_fail("Restoring inclusion resurrected a stale draft")
		return
	await _tap(KEY_K)
	if not await _keep(desk, true, raw):
		_fail("Could not stage prior to copy switch")
		return
	await _tap(KEY_UP)
	var other := Image.new()
	if other.load_png_from_buffer(first.records[0].png) != OK \
			or is_same(desk.get_node("Image").texture, opened_texture) \
			or not desk.get("_mask_draft").is_empty() or not await _check_raw_rgb(desk, other, true) \
			or not await _tray(desk, other, false):
		_fail("Draft or raw RGB crossed a verified copy boundary at a repeated ID")
		return
	await _tap(KEY_K)
	await _tap(KEY_DOWN)
	if not await _tray(desk, raw, false):
		_fail("Copy switch resurrected draft")
		return
	await _tap(KEY_K)
	if not await _keep(desk, true, raw):
		_fail("Could not stage before exit")
		return
	await _tap(KEY_O)
	if root.disable_3d:
		_fail("Leaving the Office kept normal world drawing disabled.")
		return
	await _tap(KEY_O)
	if OS.low_processor_usage_mode != prior_mode or OS.low_processor_usage_mode_sleep_usec != prior_sleep:
		_fail("Standard gallery must not acquire Office-only idle mode")
		return
	if not root.disable_3d:
		_fail("The full-window protected gallery left the covered world active.")
		return
	if not desk.visible or not desk.get("_mask_draft").is_empty() or not desk.get("_raw_revisits").is_empty() \
			or not await _keep(desk, false, raw) or not await _check_raw_rgb(desk, raw, false):
		_fail("Standard gallery acquired Office-only state or changed its RGB fallback")
		return
	await _tap(KEY_ESCAPE)
	await _tap(KEY_SPACE)
	if not await _tray(desk, raw, false):
		_fail("Office entry resurrected a closed draft")
		return
	await _tap(KEY_O)
	if desk.get("_visible_pixels") != null or not desk.get("_raw_revisits").is_empty() \
			or not desk.get("_raw_recent").is_empty():
		_fail("Closing the Office gallery must release its sources and revisit entries")
		return
	if root.disable_3d:
		_fail("Closing the protected collection did not restore the street.")
		return
	if Store.slots() != [1, 2] or Store.load_slot(1).records != first.records \
			or Store.load_slot(2).records != second.records \
			or FileAccess.get_file_as_bytes(first_path) != original_files[0] \
			or FileAccess.get_file_as_bytes(second_path) != original_files[1] \
			or current_scene.camera_observation_at(0) != second.records[0]:
		_fail("Gallery rewrote the live or protected source")
		return
	if OS.low_processor_usage_mode != prior_mode or OS.low_processor_usage_mode_sleep_usec != prior_sleep:
		_fail("Leaving the Office leaked the idle lease")
		return
	print("GSA_OTA_HIST01_OFFICE_IDLE_SCOPE_PASS")
	print("GSA_OTA_HIST01_GALLERY_DRAW_SCOPE_PASS")
	print("GSA_OTA_HIST01_OFFICE_MASK_DRAFT_PASS")
	print("GSA_OTA_HIST01_OFFICE_MASK_SOURCE_REUSE_PASS")
	print("GSA_OTA_HIST01_OFFICE_RGB_SOURCE_REUSE_PASS")
	print("GSA_OTA_HIST01_OFFICE_RAW_REVISIT_PASS")
	quit()


func _idle_ownership(prior_mode: bool, prior_sleep: int) -> bool:
	var lease = preload("res://campaign/hist_01_office_idle_lease.gd").new()
	OS.low_processor_usage_mode_sleep_usec = 4900
	OS.low_processor_usage_mode = true
	lease.acquire()
	lease.release()
	var respected := OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec == 4900
	OS.low_processor_usage_mode = prior_mode
	OS.low_processor_usage_mode_sleep_usec = prior_sleep
	return respected


func _measure_static_gallery(desk: Control) -> bool:
	if DisplayServer.get_name() == "headless" or not OS.has_feature("linux"):
		_fail("Use a native Linux renderer for this CPU comparison")
		return false
	var lease = current_scene.get("_office_idle_lease")
	var old_mode := false
	var old_sleep: int = lease.get("_previous_sleep")
	if not lease.get("_owns") or not OS.low_processor_usage_mode or not root.disable_3d or not desk.visible:
		_fail("Native real Office idle lease was not acquired")
		return false
	# Roughly two seconds per control/candidate block; wall time and
	# process CPU ticks are independent of the verifier's fixed game clock.
	var modes := [false,true,false,true,true,false]
	for i in modes.size():
		if modes[i]:
			current_scene._sync_recon_overlay_draw()
		else:
			lease.release()
		if OS.low_processor_usage_mode != modes[i]:
			_fail("Native idle lease did not match the test arm")
			return false
		var settle := Time.get_ticks_usec() + 250000
		while Time.get_ticks_usec() < settle:
			await process_frame
		var start := Time.get_ticks_usec()
		var cpu := _cpu_ticks()
		var frames := Engine.get_process_frames()
		while Time.get_ticks_usec() - start < 1800000:
			await process_frame
		var end := Time.get_ticks_usec()
		var used := _cpu_ticks() - cpu
		var steps := Engine.get_process_frames() - frames
		var p := root.get_texture().get_image()
		if cpu < 0 or used < 0 or p == null or p.get_size() != Vector2i(960, 540):
			OS.low_processor_usage_mode = old_mode
			OS.low_processor_usage_mode_sleep_usec = old_sleep
			_fail("Native CPU/visual receipt unavailable: tick=%d delta=%d frame=%s" % [cpu, used, "missing" if p == null else str(p.get_size())])
			return false
		var photo_digest := _digest(p.get_data())
		var press := Time.get_ticks_usec()
		_key(KEY_I, true)
		await process_frame
		_key(KEY_I, false)
		await RenderingServer.frame_post_draw
		var responded := Time.get_ticks_usec() - press
		if not desk.get_node("RGBPanel").visible or OS.low_processor_usage_mode:
			OS.low_processor_usage_mode = old_mode
			OS.low_processor_usage_mode_sleep_usec = old_sleep
			_fail("The same RGB keyboard action did not draw")
			return false
		var rgb_digest := _digest(root.get_texture().get_image().get_data())
		print("GSA_PRIVATE_OFFICE_IDLE_RECEIPT ", JSON.stringify({"block":i,"idle":modes[i],
			"cpu_ticks":used,"wall_usec":end-start,"frames":steps,"raw_view":photo_digest,"rgb_view":rgb_digest,"response_usec":responded}))
		# The key may repaint before _tap's second process frame.
		# Do not await another redraw on an intentionally idle canvas.
		await _tap(KEY_I)
		if desk.get_node("RGBPanel").visible or not OS.low_processor_usage_mode:
			OS.low_processor_usage_mode = old_mode
			OS.low_processor_usage_mode_sleep_usec = old_sleep
			_fail("RGB did not close via the same keyboard command")
			return false
	current_scene._sync_recon_overlay_draw()
	return true


func _digest(data: PackedByteArray) -> String:
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(data)
	return sha.finish().hex_encode()


func _cpu_ticks() -> int:
	# procfs reports file length zero. Read the live process's record
	# through cat rather than Godot's regular-file whole-buffer fast path.
	var output: Array = []
	if OS.execute("/usr/bin/cat", ["/proc/%d/stat" % OS.get_process_id()], output) != 0 or output.size() != 1:
		return -1
	var stat: String = output[0]
	var boundary := stat.rfind(")")
	if boundary < 0:
		return -1
	var entries := stat.substr(boundary + 1).strip_edges().split(" ",false)
	if entries.size() < 13:
		return -1
	return int(entries[11]) + int(entries[12])


func _check_raw_rgb(desk: Control, raw: Image, office: bool) -> bool:
	var held := desk.get("_visible_pixels") as Image
	var expected := RGB.measure(raw)
	if (held != null) != office or expected.is_empty():
		return false
	await _tap(KEY_I)
	var visible: bool = desk.get_node("RGBPanel").visible
	var rgb: Dictionary = desk.get("_measurement")
	var valid := visible and rgb == expected and is_same(desk.get("_visible_pixels"), held)
	if held != null:
		valid = valid and held.get_data() == raw.get_data()
	await _tap(KEY_I)
	return valid and not desk.get_node("RGBPanel").visible


func _keep(desk: Control, should_keep: bool, raw: Image) -> bool:
	var from_office: bool = desk.get("_from_office")
	var visible_pixels := desk.get("_visible_pixels") as Image
	if (visible_pixels != null) != from_office:
		return false
	await _tap(KEY_M)
	var mask: Control = desk.get_node("MaskPreview")
	var source := mask.get("_source") as Image
	if source == null or source.get_data() != raw.get_data() or (from_office and not is_same(source, visible_pixels)):
		return false
	await _tap(KEY_V) # Before a rectangle exists, nothing happens.
	if not mask.visible or not desk.get("_mask_draft").is_empty():
		return false
	await _tap(KEY_ENTER)
	for i in range(4):
		await _tap(KEY_LEFT)
		await _tap(KEY_UP)
	await _tap(KEY_ENTER)
	if not _texture_matches(mask.get_node("Image"), _filled(raw)):
		return false
	await _tap(KEY_V)
	var kept: bool = not desk.get("_mask_draft").is_empty()
	await _tap(KEY_ESCAPE)
	return not mask.visible and kept == should_keep and mask.get("_source") == null \
		and is_same(desk.get("_visible_pixels"), visible_pixels) and source.get_data() == raw.get_data()


func _filled(raw: Image) -> Image:
	var expected := raw.duplicate() as Image
	# Independent per-pixel oracle for the explicitly chosen rectangle.
	for y in range(MASK.position.y, MASK.end.y):
		for x in range(MASK.position.x, MASK.end.x):
			expected.set_pixel(x, y, Color8(32, 32, 32))
	return expected


func _tray(desk: Control, raw: Image, using_draft: bool) -> bool:
	await _tap(KEY_K)
	var tray: Control = desk.get_node("InputTray")
	var tile: Control = tray.get_node("Tiles/Tile0")
	var expected := _filled(raw) if using_draft else raw.duplicate() as Image
	expected.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	return tray.visible and (tile.get_node("Caption").text.contains("MASK DRAFT") == using_draft) \
		and _texture_matches(tile.get_node("Image"), expected)


func _texture_matches(node: TextureRect, expected: Image) -> bool:
	return node.texture != null and node.texture.get_image().get_data() == expected.get_data()


func _enter_cart() -> bool:
	if not await _wait_for(BRIEFING):
		return false
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	return await _wait_for(RECON)


func _capture_copy(frames: int, slot: int) -> Dictionary:
	await _drive(frames)
	await _tap(KEY_C)
	for i in range(15):
		if current_scene.get_node("HUD/PhotoPreview").visible:
			break
		await process_frame
	var raw: Dictionary = current_scene.camera_observation_at(0)
	if raw.is_empty():
		return {}
	await _tap(KEY_ESCAPE)
	await _tap(KEY_U)
	var saved := Store.load_slot(slot)
	return saved if saved.status == "verified" and saved.records == [raw] else {}


func _drive(frames: int) -> void:
	Engine.time_scale = 12.0
	_key(KEY_D, true)
	for i in range(frames):
		await physics_frame
	_key(KEY_D, false)
	await physics_frame
	Engine.time_scale = 1.0
	await physics_frame


func _wait_for(path: String) -> bool:
	for i in range(15):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _tap(code: Key) -> void:
	_key(code, true)
	await process_frame
	_key(code, false)
	await process_frame


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _fail(message: String) -> void:
	printerr("HIST-01 Office mask draft: " + message)
	quit(1)
