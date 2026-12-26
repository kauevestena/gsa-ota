extends SceneTree
## Native route, isolated storage: enter the real briefing, drive the actual
## cart, and open only the existing protected review at the original curb.
const TITLE := "res://Title.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"
const Store := preload("res://campaign/hist_01_evidence_store.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		_fail("No normal title")
		return
	for i in range(3):
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("No briefing")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		_fail("No cart route")
		return

	var cart: Node3D = current_scene.get_node("Cart")
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	var commission: Control = current_scene.get_node("HUD/Commission")
	var status: Label = current_scene.get_node("HUD/Status")
	var marker: Node3D = current_scene.get_node("OfficeMarker")
	var plaque: MeshInstance3D = marker.get_child(0)
	var user_dirs := DirAccess.get_directories_at("user://")
	if cart.position.x != 15.0 or marker.position != Vector3(232.0, 1.5, -5.0) \
			or plaque.layers != 2 or plaque.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			or marker.get_child(1).layers != 2:
		_fail("Altered start or marker entered the survey layer")
		return

	# The harness accelerates time while traveling; these are still ordinary
	# key inputs and the real cart physics, not a position override.
	await _drive(KEY_D, 285)
	if cart.position != Vector3(232.0, 0.0, 0.0):
		_fail("Office station not reached on the existing asphalt")
		return
	_key(KEY_D, true)
	await _tap(KEY_SPACE)
	_key(KEY_D, false)
	if desk.visible or commission.visible or not status.text.contains("Stop the cart"):
		_fail("Moving interaction opened the Office")
		return
	await _tap(KEY_SPACE)
	var parked := cart.position
	if desk.visible or not commission.visible or not commission.get_node("Back").has_focus() \
			or not commission.get_node("Heading").text.contains("Dona Clara") \
			or not commission.get_node("Client").text.contains("City Hall") \
			or not commission.get_node("Proposal").text.contains("twenty Commerce Street facades") \
			or not Store.slots().is_empty() or DirAccess.get_directories_at("user://") != user_dirs:
		_fail("Fresh Office did not present the original commission or unexpectedly wrote")
		return
	var handoff: String = commission.get_node("Limits").text
	var dispatch := handoff.find("accept at Dispatch")
	var field := handoff.find("offload photos to protect them")
	var review := handoff.find("Office for review")
	if dispatch < 0 or dispatch >= field or field >= review \
			or not handoff.contains("Offloading is not approval or payment") \
			or not handoff.contains("Reading this does not accept the job"):
		_fail("The read-only commission must distinguish Dispatch, offload, and Office review")
		return
	print("GSA_OTA_HIST01_COMMISSION_HANDOFF_PASS")
	var full_cover := commission.get_global_rect().encloses(root.get_visible_rect())
	var original_idle := current_scene._commission_idle_enabled as bool
	current_scene._commission_idle_enabled = true
	if current_scene._static_commission() != full_cover:
		_fail("Commission idle eligibility did not match the full canvas")
		return
	if root.disable_3d != full_cover:
		_fail("Fresh commission did not respect the viewport coverage gate")
		return
	var full_size := commission.size
	commission.size.x = minf(full_size.x, root.get_visible_rect().size.x * 0.5)
	await process_frame
	if root.disable_3d or current_scene._static_commission():
		_fail("A partial Office commission must leave the street rendered")
		return
	commission.size = full_size
	await process_frame
	if root.disable_3d != full_cover or current_scene._static_commission() != full_cover:
		_fail("Restoring full coverage did not resume the commission render mode")
		return
	current_scene._commission_idle_enabled = original_idle
	await _drive(KEY_A, 5)
	await _tap(KEY_C)
	if cart.position != parked or not current_scene.camera_observation_at(0).is_empty():
		_fail("Commission let the cart move or take a raw photo")
		return
	await _tap(KEY_ENTER)
	if commission.visible or root.disable_3d or cart.position != parked:
		_fail("Back did not return to the exact curb")
		return
	await _tap(KEY_SPACE)
	await _tap(KEY_ESCAPE)
	if commission.visible or root.disable_3d or cart.position != parked or not Store.slots().is_empty():
		_fail("Escape did not return to the curb without changes")
		return

	print("GSA_OTA_HIST01_COMMISSION_RENDER_SCOPE_PASS")

	# A corrupt-only vault is existing custody even with no live shutter.
	var vault := ProjectSettings.globalize_path(Store.VAULT)
	var corrupt_only := vault.path_join("batch-01")
	if DirAccess.make_dir_recursive_absolute(corrupt_only) != OK:
		_fail("Could not isolate unreadable-only copy test")
		return
	await _tap(KEY_SPACE)
	if desk.visible or commission.visible or not status.text.contains("No verified copy") \
			or Store.slots() != [1]:
		_fail("Existing unreadable custody was treated as a fresh Office visit")
		return
	if DirAccess.remove_absolute(corrupt_only) != OK or DirAccess.remove_absolute(vault) != OK:
		_fail("Could not reset disposable unreadable copy")
		return

	await _drive(KEY_S, 10)
	await _tap(KEY_SPACE)
	if cart.position.z != 6.0 or desk.visible or commission.visible or not status.text.contains("numbered frontage"):
		_fail("Approach from outside the native horizontal radius was allowed")
		return
	await _drive(KEY_W, 10)
	await _drive(KEY_A, 28)
	if absf(cart.position.x - 210.0) > 0.75 or cart.position.z != 0.0:
		_fail("Could not return to the real last frontage: %s" % cart.position)
		return
	await _tap(KEY_C)
	var preview: Control = current_scene.get_node("HUD/PhotoPreview")
	for i in range(15):
		if preview.visible:
			break
		await process_frame
	var observation: Dictionary = current_scene.camera_observation_at(0)
	if not preview.visible or observation.is_empty() or observation.metadata.intended_frontage != "facade_20":
		_fail("Last frontage capture regressed")
		return
	await _tap(KEY_ESCAPE)
	await _drive(KEY_D, 32)
	await _tap(KEY_SPACE)
	if commission.visible or desk.visible or not status.text.contains("protect the roll first") \
			or not Store.slots().is_empty() or current_scene.camera_observation_at(0) != observation:
		_fail("A nonempty unprotected roll lost the explicit U guidance")
		return
	await _tap(KEY_U)
	var one := Store.load_slot(1)
	if one.status != "verified" or one.records != [observation]:
		_fail("Explicit protection no longer supplies the real raw capture")
		return
	var path := Store.VAULT.path_join("batch-01/raw-%s.bin" % one.digest)
	var old_bytes := FileAccess.get_file_as_bytes(path)

	# Create an unreadable disposable higher slot. Office should never
	# pass its contents to review; regular gallery remains inspectable.
	var bad := ProjectSettings.globalize_path(Store.VAULT).path_join("batch-02")
	if DirAccess.make_dir_absolute(bad) != OK:
		_fail("Could not isolate corrupt-copy test")
		return
	await _drive(KEY_D, 32)
	await _tap(KEY_SPACE)
	if not desk.visible or not desk.get_node("Batch").text.contains(one.digest.left(10)):
		_fail("Office did not open the verified copy ahead of an unreadable one")
		return
	var original := Image.new()
	if original.load_png_from_buffer(observation.png) != OK or desk._visible_pixels == null \
			or desk._visible_pixels.get_data() != original.get_data():
		_fail("First frame did not show the fully verified capture after falling back past bad custody")
		return
	print("GSA_OTA_HIST01_OFFICE_FIRST_IMAGE_PASS")
	var raw_receipt: Dictionary = current_scene.photo_support_at(0)
	var expected := "Geometry only: visible facades %d · candidate cells %d" % [
		raw_receipt.simulated_visible_facades.size(), raw_receipt.candidate_cell_ids.size()]
	await _tap(KEY_J)
	var report := desk.get_node("ReviewStatus")
	if not report.visible or report.get_node("Geometry").text != expected \
			or not report.get_node("Checks").text.contains("Valid images: not assessed"):
		_fail("Office framing preview must match the selected photo without awarding credit")
		return
	await _tap(KEY_ESCAPE)
	await _tap(KEY_S)
	await _tap(KEY_J)
	if not report.visible or report.get_node("Geometry").text != "Geometry only: visible facades 0 · candidate cells 0":
		_fail("Excluded photo still contributed to the preview")
		return
	await _tap(KEY_ESCAPE)
	await _tap(KEY_S)
	await _tap(KEY_J)
	if report.get_node("Geometry").text != expected:
		_fail("Restoring selection did not restore the same framing data")
		return
	await _tap(KEY_DOWN)
	if not report.visible or not report.get_node("Geometry").text.is_empty() or desk._visible_pixels != null:
		_fail("Unavailable source retained the previous framing preview")
		return
	await _tap(KEY_UP)
	if report.get_node("Geometry").text != expected:
		_fail("Verified source did not restore its own framing preview")
		return
	await _tap(KEY_ESCAPE)
	print("GSA_OTA_HIST01_OFFICE_GEOMETRY_SELECTION_PASS")
	await _tap(KEY_K)
	if not desk.get_node("InputTray").visible or not desk.get_node("InputTray/Source").text.contains("1 selected"):
		_fail("Existing protected input tray was not reachable")
		return
	await _tap(KEY_ENTER)
	var source := Image.new()
	if source.load_png_from_buffer(observation.png) != OK or not desk.visible \
			or desk.get_node("Image").texture.get_image().get_data() != source.get_data():
		_fail("Office review did not show the exact protected photo")
		return
	await _tap(KEY_ESCAPE)
	await _drive(KEY_A, 13)
	await _tap(KEY_SPACE)
	if desk.visible or cart.position.x >= 227.0:
		_fail("Leaving the physical curb did not close the interaction")
		return
	await _tap(KEY_O)
	if not desk.visible or not desk.get_node("Batch").text.contains("unreadable"):
		_fail("Ordinary O no longer opens the existing gallery independently")
		return
	await _tap(KEY_K)
	if desk.get_node("InputTray/Page").text != "Raw input tray unavailable.":
		_fail("Unreadable copy supplied input material")
		return
	await _tap(KEY_O)
	if DirAccess.remove_absolute(bad) != OK or Store.slots() != [1] \
			or FileAccess.get_file_as_bytes(path) != old_bytes or Store.load_slot(1).records != [observation] \
			or observation != current_scene.camera_observation_at(0) \
			or not current_scene.camera_observation_at(1).is_empty() \
			or current_scene.get_node("HUD/Register").text != "Recon visits: 0 / 20":
		_fail("Office approach created a photo, visit or storage revision")
		return
	print("GSA_OTA_HIST01_OFFICE_APPROACH_PASS")
	print("GSA_OTA_HIST01_FRESH_COMMISSION_PASS")
	quit()


func _drive(code: Key, frames: int) -> void:
	Engine.time_scale = 12.0
	_key(code, true)
	for i in range(frames):
		await physics_frame
	_key(code, false)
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
	printerr("HIST-01 Office approach: " + message)
	quit(1)
