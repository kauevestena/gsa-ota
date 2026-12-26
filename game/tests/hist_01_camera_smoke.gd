extends SceneTree
## Headless: scalar optics/ENU witness against Gate A. Rendered: real RGB/PNG,
## earned through the ordinary keyboard path, not a generated test rectangle.

const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const Roll := preload("res://campaign/hist_01_capture_roll.gd")
const Store := preload("res://campaign/hist_01_evidence_store.gd")
const Mask := preload("res://campaign/hist_01_mask_preview.gd")
const RGB := preload("res://campaign/hist_01_rgb_readout.gd")
const Optics := preload("res://science/camera_kernel.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const TITLE := "res://Title.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"
const PNG_HEADER := [137, 80, 78, 71, 13, 10, 26, 10]


var _native_started_usec := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		_native_started_usec = Time.get_ticks_usec()
	_run.call_deferred()


func _native_phase(phase: String) -> void:
	# Use script-monotonic time, not the CI log collector's arrival time.
	printerr("GSA_OTA_HIST01_CAMERA_PHASE %s %.3f ms" % [
		phase, (Time.get_ticks_usec() - _native_started_usec) / 1000.0])


func _run() -> void:
	if Mask.rectangle_between(Sensor.IMAGE_SIZE, Vector2i(650, 380), Vector2i(632, 350)) \
			!= Rect2i(632, 350, 8, 10) \
			or Mask.rectangle_between(Sensor.IMAGE_SIZE, Vector2i(-6, -5), Vector2i(0, 0)) \
			!= Rect2i(0, 0, 1, 1):
		_fail("Reversed edge selections did not clamp inclusively")
		return
	if not _projection_witness():
		_fail("57-degree pinhole projection/ENU sign or units changed")
		return
	print("GSA_OTA_HIST01_OPTICAL_POSE_PASS")
	if not _tilted_projection_witness():
		_fail("Tilt sign, pixels or unchanged optical centre differs from Gate A projection")
		return
	print("GSA_OTA_HIST01_PITCH_PROJECTION_PASS")
	if DisplayServer.get_name() == "headless":
		if not _encoding_witness():
			_fail("Retakes must retain exact PNG bytes, shot metadata and the full byte charge")
			return
		print("GSA_OTA_HIST01_EXACT_RETAKE_ENCODING_PASS")
		if not _alternating_encoding_witness():
			_fail("Alternating retakes must keep two exact inputs and logical PNG charges")
			return
		print("GSA_OTA_HIST01_ALTERNATING_ENCODING_PASS 2")
		if not _three_view_encoding_witness():
			_fail("Three-view retakes must preserve bytes and charges without retaining a fourth image")
			return
		print("GSA_OTA_HIST01_THREE_VIEW_ENCODING_PASS 3")
		if not _preview_source_witness():
			_fail("Live preview must match the exact PNG; invalid cache entries must fall back")
			return
		print("GSA_OTA_HIST01_LIVE_PREVIEW_SOURCE_PASS 5")
		if not _capacity_witness():
			_fail("A full camera roll modified/evicted an observation")
			return
		print("GSA_OTA_HIST01_CAMERA_CAPACITY_PASS 64")
		quit()
		return
	_native_phase("title_start")
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		_fail("Cannot open the normal title")
		return
	for i in range(3):
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("Cannot open the story briefing")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		_fail("Cannot enter the recon route")
		return
	if "--fixed-fps" in OS.get_cmdline_args() and current_scene._world_idle_enabled:
		_fail("Fixed-step native camera route must not acquire the stationary world power lease")
		return
	var cart: Node3D = current_scene.get_node("Cart")
	var register: Label = current_scene.get_node("HUD/Register")
	var preview: Control = current_scene.get_node("HUD/PhotoPreview")
	var ordinal: Label = preview.get_node("Ordinal")
	var count: Label = current_scene.get_node("HUD/CaptureCount")
	await _tap(KEY_R)
	if preview.visible or count.text != "Raw photos: 0":
		_fail("Reviewing an empty roll created a photo")
		return
	await _tap(KEY_C)
	if not current_scene.camera_observation().is_empty() or preview.visible:
		_fail("Out-of-range shutter produced an observation")
		return

	_key(KEY_D, true)
	await _tap(KEY_C)
	_key(KEY_D, false)
	if not current_scene.camera_observation().is_empty() or preview.visible \
			or not current_scene.get_node("HUD/Status").text.begins_with("Stop the cart"):
		_fail("A moving shutter incorrectly produced an observation")
		return

	var images: Array[PackedByteArray] = []
	var poses: Array[float] = []
	for i in range(2):
		var frontage: Array = Route.FRONTAGES[i]
		var local := Route.local_position(frontage)
		_key(KEY_D, true)
		for tick in range(210):
			if absf(cart.position.x - local.x) < 0.25:
				break
			await physics_frame
		_key(KEY_D, false)
		await physics_frame
		await _tap(KEY_C)
		for tick in range(15):
			if preview.visible:
				break
			await process_frame
		var result: Dictionary = current_scene.camera_observation()
		if not preview.visible or result.is_empty() or not _valid_raw_image(result, frontage):
			_fail("No authentic rendered facade or pose metadata at target %d" % (i + 1))
			return
		var parked := cart.position
		_key(KEY_D, true)
		for tick in range(10):
			await physics_frame
		_key(KEY_D, false)
		if cart.position != parked:
			_fail("The cart moved while the modal preview was open")
			return
		if register.text != "Recon visits: 0 / 20":
			_fail("Shutter added an inspection credit")
			return
		images.append(result.png.duplicate())
		poses.append(result.metadata.pose.origin_enu_m[0])
		result.png[0] = 0
		result.metadata.intrinsics_px.fx = 0.0
		if current_scene.camera_observation().png[0] != 137 \
				or current_scene.camera_observation().metadata.intrinsics_px.fx <= 0.0:
			_fail("A caller modified the stored observation through a returned snapshot")
			return
		await _tap(KEY_ESCAPE if i == 0 else KEY_C)
		if preview.visible or current_scene.scene_file_path != RECON:
			_fail("Closing the image preview should return to the cart")
			return
		if i == 0:
			var first: Dictionary = current_scene.camera_observation_at(0)
			await _tap(KEY_C)
			for tick in range(15):
				if preview.visible:
					break
				await process_frame
			var retake: Dictionary = current_scene.camera_observation_at(1)
			if not preview.visible or count.text != "Raw photos: 2" or retake.is_empty() \
					or retake.metadata.capture_id == first.metadata.capture_id \
					or retake.metadata.pose != first.metadata.pose \
					or retake.metadata.trigger_monotonic_usec <= first.metadata.trigger_monotonic_usec \
					or current_scene.camera_observation_at(0) != first:
				_fail("A real shutter retake did not append and preserve the source")
				return
			await _tap(KEY_ESCAPE)
	if images[0] == images[1] or absf((poses[1] - poses[0]) - 10.0) > 0.1:
		_fail("Moving to the next frontage did not produce new pixels and an E baseline")
		return
	var before_review := []
	for i in range(3):
		var entry: Dictionary = current_scene.camera_observation_at(i)
		if entry.is_empty() or entry.metadata.capture_id != ("hist01-capture-%04d" % (i + 1)):
			_fail("Capture order and identity are not append-only")
			return
		before_review.append(entry)
	await _tap(KEY_R)
	if not preview.visible or ordinal.text != "#0003 · 3 / 3":
		_fail("R should review the latest photo without taking another")
		return
	await _tap(KEY_LEFT)
	if ordinal.text != "#0002 · 2 / 3":
		_fail("Review could not browse to the retake")
		return
	await _tap(KEY_LEFT)
	if ordinal.text != "#0001 · 1 / 3":
		_fail("Review could not browse to the first capture")
		return
	await _tap(KEY_RIGHT)
	if ordinal.text != "#0002 · 2 / 3":
		_fail("Review cannot browse forward")
		return
	await _tap(KEY_R)
	for i in range(3):
		if current_scene.camera_observation_at(i) != before_review[i]:
			_fail("Review changed stored observation bytes or metadata")
			return
	if preview.visible or not current_scene.camera_observation_at(3).is_empty() \
			or register.text != "Recon visits: 0 / 20" or count.text != "Raw photos: 3":
		_fail("Reviewing or closing the roll added visits or captures")
		return
	if not await _native_tilt_witness(before_review[2], preview, cart):
		_fail("Upward render must expose real upper material and preserve the level view")
		return
	if DirAccess.get_files_at("user://") != files or DirAccess.get_directories_at("user://") != directories:
		_fail("Preview must not create a save or write the image to disk")
		return
	var native_receipt := await _offload_native(register)
	if native_receipt.is_empty():
		_fail("Native explicit custody or exact local image review failed")
		return
	_native_phase("custody_verified_reentry_start")
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BRIEFING):
		_fail("Exiting the cart did not return to briefing")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON) or not current_scene.camera_observation().is_empty() \
			or current_scene.get_node("HUD/CaptureCount").text != "Raw photos: 0":
		_fail("A fresh cart session retained an old image roll")
		return
	await _tap(KEY_O)
	var reopened: Control = current_scene.get_node("HUD/CustodyView")
	if not reopened.visible or not reopened.get_node("Batch").text.contains(native_receipt.left(10)) \
			or not current_scene.camera_observation().is_empty() \
			or DirAccess.get_files_at("user://") != files:
		_fail("A new cart session failed to restore protected evidence without restoring the roll")
		return
	await _tap(KEY_ESCAPE)
	_native_phase("custody_reentry_verified")
	if not await _review_selection_witness(reopened):
		_fail("Protected review selection changed source, crossed albums or altered raw evidence")
		return
	print("GSA_OTA_HIST01_REVIEW_SELECTION_PASS")
	print("GSA_OTA_HIST01_REVIEW_STATUS_PASS")
	print("GSA_OTA_HIST01_MANUAL_REVISIT_PASS")
	print("GSA_OTA_HIST01_INPUT_TRAY_PASS")
	print("GSA_OTA_HIST01_CUSTODY_NATIVE_PASS")
	print("GSA_OTA_HIST01_RGB_NATIVE_PASS")
	print("GSA_OTA_HIST01_CAMERA_RENDER_PASS 2")
	print("GSA_OTA_HIST01_CAMERA_ROLL_PASS 3")
	print("GSA_OTA_HIST01_TILT_RENDER_PASS")
	_native_phase("before_quit")
	quit()


func _review_selection_witness(desk: Control) -> bool:
	# A second actual cart session starts its capture numbers at 0001
	# again, but its protected PNG and batch digest are different.
	var first := Store.load_slot(1)
	if first.status != "verified" or first.records.size() != 5:
		return false
	_native_phase("selection_225_ticks_start")
	_key(KEY_D, true)
	for tick in range(225):
		await physics_frame
	_key(KEY_D, false)
	await physics_frame
	_native_phase("selection_225_ticks_end")
	var preview: Control = current_scene.get_node("HUD/PhotoPreview")
	await _tap(KEY_C)
	await _wait_photo(preview)
	var recorded: Dictionary = current_scene.camera_observation_at(0)
	if not preview.visible or recorded.is_empty() or recorded.metadata.intended_frontage != "facade_02":
		return false
	await _tap(KEY_ESCAPE)
	await _tap(KEY_U)
	var second := Store.load_slot(2)
	if second.status != "verified" or second.records != [recorded] \
			or second.digest == first.digest or second.records[0].png == first.records[0].png:
		return false
	var shared_id: String = "hist01-capture-0001"
	if second.records[0].metadata.capture_id != shared_id or first.records[0].metadata.capture_id != shared_id:
		return false
	var first_path := Store.VAULT.path_join("batch-01/raw-%s.bin" % first.digest)
	var second_path := Store.VAULT.path_join("batch-02/raw-%s.bin" % second.digest)
	var first_bytes := FileAccess.get_file_as_bytes(first_path)
	var second_bytes := FileAccess.get_file_as_bytes(second_path)
	var status: Label = desk.get_node("Selection")
	await _tap(KEY_O)
	if not await _manual_revisit_witness(desk, first.digest, second.digest):
		return false
	if not await _input_tray_witness(desk, first, second):
		return false
	if desk.selected_photo_ids() != [shared_id] or not status.text.ends_with("included"):
		return false
	await _tap(KEY_S)
	if not desk.selected_photo_ids().is_empty() or not status.text.ends_with("excluded"):
		return false
	await _tap(KEY_M)
	await _tap(KEY_ENTER)
	await _tap(KEY_ENTER)
	await _tap(KEY_J)
	if desk.get_node("ReviewStatus").visible or not desk.get_node("MaskPreview").visible:
		return false
	await _tap(KEY_ESCAPE)
	await _tap(KEY_J)
	if not _status_is(desk, second.digest, "Selected photos: 0 of 1 · No photos selected"):
		return false
	await _tap(KEY_UP)
	if not _status_is(desk, first.digest, "Selected photos: 5 of 5"):
		return false
	await _tap(KEY_DOWN)
	if not _status_is(desk, second.digest, "Selected photos: 0 of 1 · No photos selected"):
		return false
	await _tap(KEY_ESCAPE)
	await _tap(KEY_I)
	var original_rgb: Dictionary = desk.get("_measurement")
	await _tap(KEY_J)
	if desk.get_node("ReviewStatus").visible:
		return false
	await _tap(KEY_S)  # Diagnostic mode does not choose or judge photos.
	if original_rgb.is_empty() or desk.get("_measurement") != original_rgb or not desk.selected_photo_ids().is_empty():
		return false
	await _tap(KEY_I)
	await _tap(KEY_UP)
	if desk.selected_photo_ids().size() != 5 or not shared_id in desk.selected_photo_ids():
		return false
	await _tap(KEY_S)
	if desk.selected_photo_ids().size() != 4 or shared_id in desk.selected_photo_ids():
		return false
	await _tap(KEY_RIGHT)
	if not status.text.ends_with("included") or desk.selected_photo_ids().size() != 4:
		return false
	await _tap(KEY_DOWN)
	if not desk.selected_photo_ids().is_empty():
		return false
	await _tap(KEY_S)
	if desk.selected_photo_ids() != [shared_id]:
		return false
	await _tap(KEY_J)
	if not _status_is(desk, second.digest, "Selected photos: 1 of 1"):
		return false
	await _tap(KEY_UP)
	if not _status_is(desk, first.digest, "Selected photos: 4 of 5"):
		return false
	await _tap(KEY_DOWN)
	await _tap(KEY_J)
	if desk.get_node("ReviewStatus").visible:
		return false
	var detached: Array = desk.selected_photo_ids()
	detached.clear()
	if desk.selected_photo_ids() != [shared_id]:
		return false
	await _tap(KEY_UP)
	if desk.selected_photo_ids().size() != 4 or shared_id in desk.selected_photo_ids():
		return false
	await _tap(KEY_ESCAPE)
	await _tap(KEY_O)
	if desk.selected_photo_ids() != [shared_id]:
		return false
	await _tap(KEY_UP)
	if desk.selected_photo_ids().size() != 5 or not shared_id in desk.selected_photo_ids():
		return false
	await _tap(KEY_ESCAPE)
	return not desk.visible and desk.selected_photo_ids().is_empty() \
		and Store.slots() == [1, 2] and FileAccess.get_file_as_bytes(first_path) == first_bytes \
		and FileAccess.get_file_as_bytes(second_path) == second_bytes \
		and current_scene.camera_observation_at(0) == recorded \
		and current_scene.get_node("HUD/Register").text == "Recon visits: 0 / 20"


func _input_tray_witness(desk: Control, first: Dictionary, second: Dictionary) -> bool:
	var tray: Control = desk.get_node("InputTray")
	var tiles: Control = tray.get_node("Tiles")
	await _tap(KEY_S)
	await _tap(KEY_K)
	if not tray.visible or tray.get_node("Page").text != "No selected photos.":
		return false
	await _tap(KEY_ENTER)
	if not tray.visible:
		return false
	await _tap(KEY_K)
	await _tap(KEY_S)
	await _tap(KEY_K)
	if not _tray_matches(tray, second, 0, 0):
		return false
	await _tap(KEY_ENTER)
	if tray.visible or not _desk_matches(desk, second.records[0]):
		return false
	await _tap(KEY_UP)
	await _tap(KEY_K)
	if not _tray_matches(tray, first, 0, 0):
		return false
	for i in range(4):
		await _tap(KEY_RIGHT)
	if not _tray_matches(tray, first, 4, 0) or tiles.get_child(1).get_node("Image").texture != null \
			or tray.get_node("Page").text != "Input 5 of 5 · Page 2 of 2":
		return false
	for _repeat in 6:
		await _tap(KEY_LEFT)
		if not _tray_matches(tray, first, 0, 0) or not _tray_matches(tray, first, 3, 3):
			return false
		await _tap(KEY_RIGHT)
		if not _tray_matches(tray, first, 4, 0):
			return false
	await _tap(KEY_ENTER)
	if tray.visible or not _desk_matches(desk, first.records[4]):
		return false
	for tile: Control in tiles.get_children():
		if tile.get_node("Image").texture != null:
			return false
	await _tap(KEY_S)
	await _tap(KEY_K)
	for i in range(5):
		await _tap(KEY_RIGHT)
	if not _tray_matches(tray, first, 3, 3) or tray.get_node("Page").text != "Input 4 of 4 · Page 1 of 1":
		return false
	await _tap(KEY_K)
	await _tap(KEY_S)
	await _tap(KEY_K)
	await _tap(KEY_RIGHT)
	# Disposable in-memory fault only: a pictured source disappears after
	# opening. Returning must fail closed, never open a different ordinal.
	var active_records: Array = desk.get("_records")
	var stable := active_records[1] as Dictionary
	active_records[1] = active_records[0]
	await _tap(KEY_ENTER)
	active_records[1] = stable
	if not tray.visible:
		return false
	await _tap(KEY_K)
	# A source with unavailable pixels also keeps its slot and count. No
	# protected file is changed; restore the disposable live test cache.
	var retained: Dictionary = active_records[0]
	var missing := retained.duplicate()
	missing["png"] = PackedByteArray()
	active_records[0] = missing
	await _tap(KEY_K)
	var unavailable: Control = tiles.get_child(0)
	var kept_place: bool = unavailable.visible and unavailable.get_node("Image").texture == null \
		and unavailable.get_node("Caption").text == "#0001 · Unavailable" \
		and tray.get_node("Page").text == "Input 1 of 5 · Page 1 of 2"
	await _tap(KEY_ENTER)
	var failed_closed: bool = tray.visible
	await _tap(KEY_K)
	active_records[0] = retained
	if not kept_place or not failed_closed:
		return false
	await _tap(KEY_DOWN)
	return not tray.visible and _desk_matches(desk, second.records[0])


func _tray_matches(tray: Control, source: Dictionary, index: int, slot: int) -> bool:
	if not tray.visible or not tray.get_node("Source").text.contains(source.digest.left(10)):
		return false
	var tile: Control = tray.get_node("Tiles").get_child(slot)
	var current: Texture2D = tile.get_node("Image").texture
	var expected := Image.new()
	if current == null or expected.load_png_from_buffer(source.records[index].png) != OK:
		return false
	expected.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	return current.get_width() == 320 and current.get_height() == 180 \
		and current.get_image().get_data() == expected.get_data() \
		and tile.get_node("Caption").text.begins_with("#" + source.records[index].metadata.capture_id.right(4))


func _desk_matches(desk: Control, source: Dictionary) -> bool:
	var current: Texture2D = desk.get_node("Image").texture
	var expected := Image.new()
	return current != null and expected.load_png_from_buffer(source.png) == OK \
		and current.get_image().get_data() == expected.get_data()


func _manual_revisit_witness(desk: Control, first: String, second: String) -> bool:
	var note: Control = current_scene.get_node("HUD/Revisit")
	var label: Label = note.get_node("Text")
	var cart: Node3D = current_scene.get_node("Cart")
	var parked := cart.position
	var raw: Dictionary = current_scene.camera_observation_at(0)
	await _tap(KEY_S)
	await _tap(KEY_B)
	if not desk.selected_photo_ids().is_empty() or not desk.visible or not note.visible \
			or not label.text.contains("frontage 02 · alongside") or not label.text.contains(second.left(10)) \
			or not label.text.contains("photo 0001") or cart.position != parked:
		return false
	await _tap(KEY_ESCAPE)
	_native_phase("revisit_150_ticks_start")
	_key(KEY_A, true)
	for tick in range(150):
		await physics_frame
	_key(KEY_A, false)
	await physics_frame
	if not label.text.contains("east along the cart route"):
		return false
	_native_phase("revisit_150_ticks_end")
	_native_phase("revisit_186_ticks_start")
	_key(KEY_D, true)
	for tick in range(186):
		await physics_frame
	_key(KEY_D, false)
	await physics_frame
	if not label.text.contains("west along the cart route"):
		return false
	_native_phase("revisit_186_ticks_end")
	await _tap(KEY_O)
	await _tap(KEY_UP)
	await _tap(KEY_J)
	await _tap(KEY_B)
	if not label.text.contains(second.left(10)):
		return false
	await _tap(KEY_J)
	await _tap(KEY_I)
	await _tap(KEY_B)
	if not label.text.contains(second.left(10)):
		return false
	await _tap(KEY_I)
	await _tap(KEY_M)
	await _tap(KEY_B)
	if not label.text.contains(second.left(10)):
		return false
	await _tap(KEY_M)
	await _tap(KEY_B)
	if not label.text.contains("frontage 01") or not label.text.contains(first.left(10)) \
			or not label.text.contains("photo 0001") or not label.text.contains("west along the cart route"):
		return false
	await _tap(KEY_ESCAPE)
	await _tap(KEY_B)
	if note.visible or current_scene.camera_observation_at(0) != raw \
			or not current_scene.camera_observation_at(1).is_empty() \
			or current_scene.get_node("HUD/Register").text != "Recon visits: 0 / 20":
		return false
	await _tap(KEY_O)
	return desk.visible and not note.visible


func _status_is(desk: Control, digest: String, scope: String) -> bool:
	var panel: Control = desk.get_node("ReviewStatus")
	if not panel.visible or panel.get_node("Digest").text != "SHA-256: " + digest \
			or panel.get_node("Scope").text != scope:
		return false
	return panel.get_node("Checks").text.split("not assessed").size() == 6


func _offload_native(register: Label) -> String:
	if not Store.slots().is_empty():
		return ""
	var before := []
	for i in range(5):
		before.append(current_scene.camera_observation_at(i))
	await _tap(KEY_U)
	var stored := Store.load_slot(1)
	if stored.status != "verified" or stored.records != before:
		return ""
	await _tap(KEY_U)
	if Store.slots() != [1] or not current_scene.get_node("HUD/Status").text.contains("already protected"):
		return ""
	var stage := ProjectSettings.globalize_path(Store.VAULT).path_join(".incoming")
	if DirAccess.make_dir_absolute(stage) != OK:
		return ""
	await _tap(KEY_U)
	var removed := DirAccess.remove_absolute(stage)
	if removed != OK or not current_scene.get_node("HUD/Status").text.contains("interrupted"):
		return ""
	var path := Store.VAULT.path_join("batch-01/raw-%s.bin" % stored.digest)
	var on_disk := FileAccess.get_file_as_bytes(path)
	if on_disk.is_empty():
		return ""
	await _tap(KEY_O)
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	if not desk.visible or not desk.get_node("Batch").text.contains(stored.digest.left(10)):
		return ""
	await _tap(KEY_RIGHT)
	var decoded := Image.new()
	if not desk.get_node("Caption").text.ends_with("level") or decoded.load_png_from_buffer(before[1].png) != OK:
		return ""
	var rendered: Image = desk.get_node("Image").texture.get_image()
	if rendered.get_data() != decoded.get_data() or not await _rgb_review_witness(desk, before, decoded):
		return ""
	var original := Image.new()
	if original.load_png_from_buffer(before[2].png) != OK or not await _mask_witness(desk, original):
		return ""
	if Store.load_slot(1).records != before:
		return ""
	print("GSA_OTA_HIST01_MASK_NATIVE_PASS")
	_native_phase("mask_verified")
	await _tap(KEY_ESCAPE)
	_native_phase("unavailable_custody_start")
	if not await _unavailable_rgb_witness(desk):
		return ""
	for i in range(5):
		if current_scene.camera_observation_at(i) != before[i]:
			return ""
	return stored.digest if not desk.visible and register.text == "Recon visits: 0 / 20" \
		and FileAccess.get_file_as_bytes(path) == on_disk and Store.slots() == [1] else ""


func _rgb_review_witness(desk: Control, stored: Array, first_image: Image) -> bool:
	var panel: Control = desk.get_node("RGBPanel")
	var readout: Label = panel.get_node("Readout")
	if panel.visible or not desk.get("_measurement").is_empty():
		return false
	await _tap(KEY_I)
	var first: Dictionary = desk.get("_measurement")
	if not panel.visible or first.is_empty() or first != RGB.measure(first_image) \
			or not readout.text.contains("not exposure"):
		return false
	await _tap(KEY_RIGHT)
	if panel.visible or not desk.get("_measurement").is_empty() \
			or not desk.get_node("Caption").text.contains("facade_02"):
		return false
	await _tap(KEY_I)
	var second_image := Image.new()
	if second_image.load_png_from_buffer(stored[2].png) != OK:
		return false
	var second: Dictionary = desk.get("_measurement")
	if not panel.visible or second.is_empty() or second != RGB.measure(second_image) or second == first:
		return false
	for repeat in 4:
		await _tap(KEY_LEFT)
		await _tap(KEY_I)
		if not panel.visible or desk.get("_measurement") != first:
			return false
		await _tap(KEY_RIGHT)
		await _tap(KEY_I)
		if not panel.visible or desk.get("_measurement") != second:
			return false
	if desk.get("_rgb_by_capture").size() != 2:
		return false
	print("GSA_OTA_HIST01_RGB_REVISIT_PASS")
	await _tap(KEY_I)
	return not panel.visible and desk.get("_measurement").is_empty()


func _mask_witness(desk: Control, original: Image) -> bool:
	var mask: Control = desk.get_node("MaskPreview")
	var rgb: Control = desk.get_node("RGBPanel")
	var selection: Array = desk.selected_photo_ids()
	await _tap(KEY_I)
	var diagnostic: Dictionary = desk.get("_measurement")
	await _tap(KEY_M)
	if mask.visible or not rgb.visible or desk.get("_measurement") != diagnostic:
		return false
	await _tap(KEY_I)
	await _tap(KEY_M)
	if not mask.visible or not mask.get_node("Heading").text.contains("Raw simulated"):
		return false
	var texture: TextureRect = mask.get_node("Image")
	if texture.texture.get_image().get_data() != original.get_data():
		return false
	await _tap(KEY_ENTER)
	await _tap(KEY_LEFT)
	await _tap(KEY_UP)
	await _tap(KEY_LEFT, true)
	if mask.get_node("Status").text != "Pixel (311, 172) · First (320, 180) · Enter: preview mask":
		return false
	await _tap(KEY_S)
	await _tap(KEY_I)
	if rgb.visible or desk.selected_photo_ids() != selection:
		return false
	await _tap(KEY_ENTER)
	if not mask.get_node("Heading").text.contains("Not saved") \
			or not mask.get_node("Status").text.contains("311–320, 172–180"):
		return false
	var trial: Image = texture.texture.get_image()
	var a := original.get_data()
	var b := trial.get_data()
	var channels := 3 if original.get_format() == Image.FORMAT_RGB8 else 4
	var differences := 0
	for y in range(360):
		for x in range(640):
			var inside := x >= 311 and x <= 320 and y >= 172 and y <= 180
			var offset := (y * 640 + x) * channels
			for k in range(channels):
				var expected := (32 if k < 3 else 255) if inside else a[offset + k]
				if b[offset + k] != expected:
					return false
				differences += int(b[offset + k] != a[offset + k])
	if differences <= 0 or desk.get_node("Image").texture.get_image().get_data() != a:
		return false
	await _tap(KEY_ESCAPE)
	if mask.visible or texture.texture != null or not desk.visible or desk.selected_photo_ids() != selection:
		return false
	await _tap(KEY_I)
	if desk.get("_measurement") != diagnostic:
		return false
	await _tap(KEY_I)
	await _tap(KEY_M)
	await _tap(KEY_ENTER)
	await _tap(KEY_M)
	if mask.visible or texture.texture != null or desk.get_node("Image").texture.get_image().get_data() != a:
		return false
	var photo: int = desk.get("_photo")
	await _tap(KEY_M)
	await _tap(KEY_O)
	if mask.visible or texture.texture != null or desk.visible:
		return false
	await _tap(KEY_O)
	for i in range(photo):
		await _tap(KEY_RIGHT)
	return desk.visible and not mask.visible and desk.get_node("Image").texture.get_image().get_data() == a


func _unavailable_rgb_witness(desk: Control) -> bool:
	# This test never alters the verified first batch. A disposable malformed
	# batch in isolated native test data forces the actual unavailable UI.
	var dir := ProjectSettings.globalize_path(Store.VAULT).path_join("batch-08")
	if DirAccess.make_dir_absolute(dir) != OK:
		return false
	var test_file := dir.path_join("broken-fixture.bin")
	var stage := FileAccess.open(test_file, FileAccess.WRITE)
	if stage == null:
		return false
	stage.store_string("invalid")
	stage.close()
	await _tap(KEY_O)
	await _tap(KEY_K)
	var tray: Control = desk.get_node("InputTray")
	if not tray.visible or tray.get_node("Page").text != "Raw input tray unavailable.":
		return false
	await _tap(KEY_ENTER)
	if not tray.visible:
		return false
	await _tap(KEY_K)
	await _tap(KEY_B)
	if current_scene.get_node("HUD/Revisit").visible:
		return false
	await _tap(KEY_M)
	if desk.get_node("MaskPreview").visible:
		return false
	await _tap(KEY_J)
	var review: Control = desk.get_node("ReviewStatus")
	if not review.visible or not review.get_node("Source").text.ends_with("Unreadable") \
			or not review.get_node("Digest").text.is_empty() \
			or review.get_node("Scope").text != "No verified selection is available for this copy.":
		return false
	await _tap(KEY_UP)
	if not _status_is(desk, Store.load_slot(1).digest, "Selected photos: 5 of 5"):
		return false
	await _tap(KEY_DOWN)
	await _tap(KEY_ESCAPE)
	await _tap(KEY_S)
	var no_selection: bool = desk.selected_photo_ids().is_empty() \
		and desk.get_node("Selection").text == "Review list unavailable"
	await _tap(KEY_I)
	var panel: Control = desk.get_node("RGBPanel")
	var failed_closed: bool = desk.visible and panel.visible and desk.get("_measurement").is_empty() \
		and desk.get("_rgb_by_capture").is_empty() and desk.get("_rgb_recent").is_empty() \
		and panel.get_node("Readout").text.begins_with("RGB readout unavailable")
	await _tap(KEY_UP)
	var reset: bool = not panel.visible and desk.get("_measurement").is_empty() \
		and desk.get_node("Batch").text.begins_with("Copy 01")
	await _tap(KEY_ESCAPE)
	var cleaned := DirAccess.remove_absolute(test_file) == OK and DirAccess.remove_absolute(dir) == OK
	return no_selection and failed_closed and reset and cleaned and not desk.visible


func _native_tilt_witness(level: Dictionary, preview: Control, cart: Node3D) -> bool:
	var parked := cart.position
	var calibration: Label = preview.get_node("Calibration")
	var heading: Label = preview.get_node("Heading")
	await _tap(KEY_T)
	await _tap(KEY_C)
	await _wait_photo(preview)
	var tilted: Dictionary = current_scene.camera_observation_at(3)
	if not preview.visible or tilted.is_empty() or tilted.png == level.png \
			or tilted.metadata.pose.origin_enu_m != level.metadata.pose.origin_enu_m \
			or tilted.metadata.intrinsics_px != level.metadata.intrinsics_px \
			or tilted.metadata.qc_status != "not_evaluated" or cart.position != parked \
			or not calibration.text.contains("+26° up") or not heading.text.ends_with("02") \
			or not _real_upper_material(level, tilted):
		return false

	await _tap(KEY_ESCAPE)
	await _tap(KEY_T)
	await _tap(KEY_C)
	await _wait_photo(preview)
	var restored: Dictionary = current_scene.camera_observation_at(4)
	if not preview.visible or restored.is_empty() or restored.png != level.png \
			or restored.metadata.pose != level.metadata.pose or not calibration.text.ends_with("level"):
		return false
	await _tap(KEY_LEFT)
	if not calibration.text.ends_with("+26° up") or not heading.text.ends_with("02"):
		return false
	await _tap(KEY_ESCAPE)
	return not preview.visible and cart.position == parked \
		and current_scene.camera_observation_at(2) == level \
		and current_scene.camera_observation_at(3) == tilted \
		and current_scene.get_node("HUD/CaptureCount").text == "Raw photos: 5" \
		and current_scene.get_node("HUD/Register").text == "Recon visits: 0 / 20"


func _wait_photo(preview: Control) -> void:
	for tick in range(15):
		if preview.visible:
			return
		await process_frame


func _real_upper_material(level: Dictionary, tilted: Dictionary) -> bool:
	# These coordinates lie in the rendered upper window panel and adjoining
	# masonry at the OTA adaptation of canonical facade_02. Neither point is
	# a surveyed checkpoint, and these tests do not certify captured area.
	var frontage: Array = Route.FRONTAGES[1]
	var upper_window := [frontage[1] + 1.35, frontage[2] - 0.076, 106.35]
	var upper_wall := [frontage[1] + 2.0, frontage[2] + 0.05, 106.35]
	var k: Dictionary = tilted.metadata.intrinsics_px
	if _project(k, level.metadata.pose, upper_window).x >= 0:
		return false
	var window := _project(k, tilted.metadata.pose, upper_window)
	var wall := _project(k, tilted.metadata.pose, upper_wall)
	var pixels := Image.new()
	return window.x >= 0 and wall.x >= 0 and pixels.load_png_from_buffer(tilted.png) == OK \
		and pixels.get_size() == Sensor.IMAGE_SIZE \
		and pixels.get_pixelv(Vector2i(wall)).get_luminance() \
			> pixels.get_pixelv(Vector2i(window)).get_luminance() + 0.08


func _tilted_projection_witness() -> bool:
	var pose := Sensor.pose_in_enu(Sensor.optical_pose(Vector3(30, 0, 0), 26.0))
	var k := Sensor.optics()
	var sine := sin(deg_to_rad(26.0))
	var cosine := cos(deg_to_rad(26.0))
	# At exactly 5 m north and 4.9 m up, derive the pixel independently
	# using the rotated down and forward components from the pinned Gate A.
	var expected_v: float = k.cy + k.fy * (5.0 * sine - 4.9 * cosine) / (5.0 * cosine + 4.9 * sine)
	var measured := _project(k, pose, [500030, 7400005, 106.35])
	return measured.distance_to(Vector2(320.0, expected_v)) < 0.001 \
		and pose.origin_enu_m == Sensor.pose_in_enu(Sensor.optical_pose(Vector3(30, 0, 0))).origin_enu_m \
		and absf(pose.forward_enu[1] - cosine) < 0.000001 \
		and absf(pose.forward_enu[2] - sine) < 0.000001


func _encoding_witness() -> bool:
	var roll := Roll.new()
	var picture := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGBA8)
	picture.fill(Color("#37505e"))
	var pose := Sensor.optical_pose(Vector3(20.0, 0.0, 0.0))
	var different := Sensor.optical_pose(Vector3(30.0, 0.0, 0.0), 1.0, 5.0)
	var byte_charge := 0
	var first_png := PackedByteArray()
	for i in range(6):
		if i == 2:
			picture.set_pixel(17, 4, Color("#37515e"))
		if i == 3:
			picture.convert(Image.FORMAT_RGB8)
		if i == 4:
			picture.generate_mipmaps()
		if i == 5:
			picture.clear_mipmaps()
		var png := picture.save_png_to_buffer()
		var trigger := Time.get_ticks_usec()
		var actual_pose := pose if i == 0 else different
		if roll.append_render(picture, actual_pose, "facade_01", trigger) != "captured":
			return false
		var shot := roll.snapshot_at(i)
		var digest := HashingContext.new()
		if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(png) != OK:
			return false
		byte_charge += png.size()
		if shot.png != png or shot.metadata.png_sha256 != digest.finish().hex_encode() \
				or shot.metadata.trigger_monotonic_usec != trigger \
				or shot.metadata.pose != Sensor.pose_in_enu(actual_pose) \
				or shot.metadata.capture_id != "hist01-capture-%04d" % (i + 1) \
				or roll._png_bytes != byte_charge:
			return false
		if i == 0:
			first_png = png
		if i == 1 and (shot.png != first_png or roll._png_bytes != 2 * png.size()):
			return false
	return roll.snapshot_at(0).png == first_png and roll.capture_count() == 6


func _alternating_encoding_witness() -> bool:
	var roll := Roll.new()
	var cache := roll._recent_encoding
	var a := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGBA8)
	a.fill(Color("#784939"))
	var b := a.duplicate() as Image
	b.set_pixel(320, 180, Color("#784a39"))
	var c := a.duplicate() as Image
	c.convert(Image.FORMAT_RGB8)
	var d := b.duplicate() as Image
	d.generate_mipmaps()
	var sequence: Array[Image] = [a, b, a, b, c, d, a]
	var charged := 0
	var png_a := a.save_png_to_buffer()
	var png_b := b.save_png_to_buffer()
	var counter := 0
	for image in sequence:
		var pose := Sensor.optical_pose(Vector3(30.0, 0.0, counter * 0.12), 0.0, counter * 2.0)
		var expected := image.save_png_to_buffer()
		var trigger := Time.get_ticks_usec()
		if roll.append_render(image, pose, "facade_01", trigger) != "captured":
			return false
		var record := roll.snapshot_at(counter)
		var hasher := HashingContext.new()
		if hasher.start(HashingContext.HASH_SHA256) != OK or hasher.update(expected) != OK:
			return false
		var digest := hasher.finish().hex_encode()
		charged += expected.size()
		if record.png != expected or record.metadata.png_sha256 != digest or roll._png_bytes != charged \
				or record.metadata.pose != Sensor.pose_in_enu(pose) or record.metadata.trigger_monotonic_usec != trigger \
				or record.metadata.capture_id != "hist01-capture-%04d" % (counter + 1):
			return false
		if counter == 2 and (cache._bytes != png_a or cache._prior_bytes != png_b):
			return false
		if counter == 3 and (cache._bytes != png_b or cache._prior_bytes != png_a):
			return false
		if counter in [4, 5] and (cache._format != Image.FORMAT_RGB8 or cache._prior_bytes != png_b):
			return false
		if counter == 6 and (cache._bytes != png_a or cache._prior_format != Image.FORMAT_RGB8):
			return false
		counter += 1
	return roll.capture_count() == sequence.size() and roll.snapshot_at(0).png == png_a \
		and roll.snapshot_at(1).png == png_b and Roll.new()._recent_encoding._pixels.is_empty()


func _three_view_encoding_witness() -> bool:
	var roll := Roll.new()
	var cache := roll._recent_encoding
	var pictures: Array[Image] = []
	var pngs: Array[PackedByteArray] = []
	for key in 4:
		var image := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGBA8)
		image.fill(Color("#784939"))
		image.set_pixel(320, 180, Color8(36 + key * 23, 72, 54))
		pictures.append(image)
		pngs.append(image.save_png_to_buffer())
	var timeline := [0, 1, 2, 0, 1, 2, 1, 3]
	var want := [[0], [1, 0], [2, 1, 0], [0, 2, 1], [1, 0, 2], [2, 1, 0], [1, 2, 0], [3, 1, 2]]
	var bytes := 0
	for i in timeline.size():
		var key: int = timeline[i]
		var pose := Sensor.optical_pose(Vector3(20.0, 0.0, 0.0), 0.0, (key - 1.0) * 15.0)
		var trigger := Time.get_ticks_usec()
		if roll.append_render(pictures[key], pose, "facade_01", trigger) != "captured":
			return false
		var record := roll.snapshot_at(i)
		bytes += pngs[key].size()
		if record.png != pngs[key] or record.metadata.capture_id != "hist01-capture-%04d" % (i + 1) \
				or record.metadata.pose != Sensor.pose_in_enu(pose) or record.metadata.trigger_monotonic_usec != trigger \
				or roll._png_bytes != bytes:
			return false
		var old := [cache._bytes, cache._prior_bytes, cache._older_bytes]
		for lane in old.size():
			if lane >= want[i].size():
				if not old[lane].is_empty():
					return false
			elif old[lane] != pngs[want[i][lane]]:
				return false
	return roll.snapshot_at(0).png == pngs[0] and Roll.new()._recent_encoding._older_pixels.is_empty()


func _preview_source_witness() -> bool:
	var roll := Roll.new()
	var pose := Sensor.optical_pose(Vector3(20.0, 0.0, 0.0))
	var expected: Array[PackedByteArray] = []
	var charge := 0
	for i in 5:
		var format := Image.FORMAT_RGB8 if i == 1 or i == 3 else Image.FORMAT_RGBA8
		var picture := Image.create_empty(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, format)
		picture.fill(Color8(41 + i * 23, 105 - i * 7, 75 + i * 9, 0 if i == 0 else 255))
		picture.set_pixel(317, 181, Color8(186, 32, 92, 113 if i == 2 else 255))
		if i == 4:
			picture.generate_mipmaps()
		var png := picture.save_png_to_buffer()
		if roll.append_render(picture, pose, "facade_01", Time.get_ticks_usec()) != "captured":
			return false
		expected.append(png)
		charge += png.size()
	for i in expected.size():
		var decoded := Image.new()
		if decoded.load_png_from_buffer(expected[i]) != OK:
			return false
		var from_roll := roll.image_at(i)
		if from_roll == null or from_roll.get_format() != decoded.get_format() \
				or from_roll.get_data() != decoded.get_data() or from_roll.has_mipmaps():
			return false
		from_roll.fill(Color.BLACK)
		if roll.image_at(i).get_data() != decoded.get_data() or roll.snapshot_at(i).png != expected[i]:
			return false
	# The current recent source is entry 3; a mipmapped input cannot
	# replace it. Wrong digest, bytes or raw length must decode the PNG.
	var cache := roll._recent_encoding
	var digest := cache._digest
	var png := cache._bytes
	var data := cache._pixels
	var decoded := Image.new()
	if png != expected[3] or decoded.load_png_from_buffer(expected[3]) != OK:
		return false
	cache._digest = "unmatched"
	if roll.image_at(3).get_data() != decoded.get_data():
		return false
	cache._digest = digest
	cache._bytes = expected[0]
	if roll.image_at(3).get_data() != decoded.get_data():
		return false
	cache._bytes = png
	cache._pixels = PackedByteArray([1,2,3])
	if roll.image_at(3).get_data() != decoded.get_data():
		return false
	cache._pixels = data
	return roll._png_bytes == charge and roll.capture_count() == 5 and roll.image_at(-1) == null


func _capacity_witness() -> bool:
	# Uniform bytes here test archive ownership/caps only; the native branch
	# above proves images on the real artist-authored Commerce Street surfaces.
	var roll := Roll.new()
	var fixture := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	fixture.fill(Color("#37505e"))
	var pose := Sensor.optical_pose(Vector3(20.0, 0.0, 0.0))
	if roll.append_render(null, pose, "facade_01", Time.get_ticks_usec()) != "unavailable":
		return false
	if roll.append_render(fixture, pose, "facade_01", Time.get_ticks_usec()) != "captured":
		return false
	var first := roll.snapshot_at(0)
	for i in range(1, Roll.MAX_CAPTURES):
		if roll.append_render(fixture, pose, "facade_01", Time.get_ticks_usec()) != "captured":
			return false
	var final := roll.snapshot_at(Roll.MAX_CAPTURES - 1)
	return not roll.can_begin_capture() \
		and roll.append_render(fixture, pose, "facade_20", Time.get_ticks_usec()) == "full" \
		and roll.capture_count() == Roll.MAX_CAPTURES and roll.snapshot_at(0) == first \
		and roll.snapshot_at(Roll.MAX_CAPTURES - 1) == final \
		and Roll.fits(2, Roll.MAX_PNG_BYTES - 1, 1) \
		and not Roll.fits(2, Roll.MAX_PNG_BYTES - 1, 2)


func _projection_witness() -> bool:
	var k := Sensor.optics()
	var pose := Sensor.pose_in_enu(Sensor.optical_pose(Vector3(20.0, 0.0, 0.0)))
	# Independent focal-length and projection reference at E500020, N7400005, U101.
	# With the 1.45 m mount at street datum 100 m, the centre is 0.45 m down, 5 m forward.
	var reference_fx := 331.5187594860225
	var point: Array = Route.FRONTAGES[0].slice(1)
	var pixel := _project(k, pose, point)
	var inverse := Optics.ray(k, [320.0, 180.0])
	return absf(k.fx - reference_fx) < 0.001 and k.fy == k.fx \
		and pose.origin_enu_m[0] == 500020.0 and pose.origin_enu_m[1] == 7400000.0 \
		and absf(pose.origin_enu_m[2] - 101.45) < 0.00001 \
		and pose.right_enu == [1.0, 0.0, 0.0] and pose.down_enu == [0.0, 0.0, -1.0] \
		and pose.forward_enu == [0.0, 1.0, 0.0] \
		and pixel.distance_to(Vector2(320.0, 180.0 + reference_fx * 0.45 / 5.0)) < 0.001 \
		and inverse.get("direction") == [0.0, 0.0, 1.0]


func _valid_raw_image(sample: Dictionary, frontage: Array) -> bool:
	var m: Dictionary = sample.metadata
	var png: PackedByteArray = sample.png
	var decoded := Image.new()
	var digest := HashingContext.new()
	if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(png) != OK \
			or m.png_sha256 != digest.finish().hex_encode() \
			or m.session_started_monotonic_usec > m.trigger_monotonic_usec:
		return false
	if Array(png.slice(0, 8)) != PNG_HEADER or decoded.load_png_from_buffer(png) != OK \
			or decoded.get_size() != Sensor.IMAGE_SIZE or m.intended_frontage != frontage[0] \
			or m.pose.origin_enu_m[1] != 7400000.0 or m.trigger_monotonic_usec <= 0 \
			or m.intrinsics_px != Sensor.optics() or m.source != "simulation_scene_renderer" \
			or m.pose_provenance != "ideal_simulation_mount_not_a_gnss_measurement" \
			or m.qc_status != "not_evaluated" or m.privacy_status != "not_evaluated":
		return false
	# Sample inside the actual authored storefront window and the adjacent wall,
	# not the projected marker. The two real materials must differ in luminance.
	var wall := _project(m.intrinsics_px, m.pose, [frontage[1] - 0.65, frontage[2] + 0.05, 101.8])
	var window := _project(m.intrinsics_px, m.pose, [frontage[1] - 2.0, frontage[2] - 0.09, 101.96])
	return wall.x >= 0 and window.x >= 0 \
		and decoded.get_pixelv(Vector2i(wall)).get_luminance() \
			> decoded.get_pixelv(Vector2i(window)).get_luminance() + 0.08


func _project(k: Dictionary, pose: Dictionary, point_enu: Array) -> Vector2:
	var relative: Array[float] = [
		point_enu[0] - pose.origin_enu_m[0], point_enu[1] - pose.origin_enu_m[1],
		point_enu[2] - pose.origin_enu_m[2]]
	var camera: Array[float] = []
	for axis: Array in [pose.right_enu, pose.down_enu, pose.forward_enu]:
		camera.append(relative[0] * axis[0] + relative[1] * axis[1] + relative[2] * axis[2])
	var result := Optics.project(k, camera)
	if not result.has("pixel"):
		return Vector2(-1, -1)
	return Vector2(result.pixel[0], result.pixel[1])


func _wait_for(path: String) -> bool:
	for tick in range(15):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _tap(code: Key, shift: bool = false) -> void:
	_key(code, true, shift)
	await process_frame
	_key(code, false, shift)
	await process_frame


func _key(code: Key, down: bool, shift: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.shift_pressed = shift
	Input.parse_input_event(event)


func _fail(message: String) -> void:
	printerr("HIST-01 camera: " + message)
	quit(1)
