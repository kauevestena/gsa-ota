extends SceneTree
## Test-only bridge from a fresh native draw in the ordinary recon World3D.
## The live Scout C/U/O path is not a story acquisition caller.

const Start := preload("res://campaign/hist_01_assignment_start.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Commit := preload("res://campaign/hist_01_assigned_commit.gd")
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const Store := preload("res://campaign/hist_01_evidence_store.gd")
const TITLE := "res://Title.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"

var _readbacks := 0
var _observations: Array[RefCounted] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_fail("Assignment renderer witness requires a native window")
		return
	var user_files := DirAccess.get_files_at("user://")
	var user_dirs := DirAccess.get_directories_at("user://")
	if FileAccess.file_exists(Store.VAULT) or DirAccess.dir_exists_absolute(Store.VAULT):
		_fail("Use a fresh user data directory")
		return
	var disposable := DirAccess.create_temp("ota-assignment-render")
	if disposable == null or disposable.get_current_dir().begins_with(\
			ProjectSettings.globalize_path("user://").path_join("")):
		_fail("Assignment slot must be disposable and separate from user data")
		return
	var slot_path := disposable.get_current_dir().path_join("test-slot")
	var slot := Start.open_slot(slot_path, "ordinary")
	var accepted: Dictionary = slot.start()
	var source := Captures.open(slot)
	if accepted.get("outcome") != "started" or source == null:
		_fail("No isolated active assignment")
		return
	var committed_path := slot_path.path_join(Start.COMMITTED)
	var committed_hash := FileAccess.get_sha256(committed_path)

	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		_fail("Cannot boot the ordinary title")
		return
	for _tab in range(3):
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("Cannot select Story briefing at the title")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		_fail("Cannot select Scout at the briefing")
		return
	var scene := current_scene as Node3D
	var cart := scene.get_node("Cart") as Node3D
	var frontage: Array = Route.FRONTAGES.front()
	var site := Route.local_position(frontage)
	_key(KEY_D, true)
	for tick in range(210):
		if absf(cart.position.x - site.x) < 0.25:
			break
		await physics_frame
	_key(KEY_D, false)
	await physics_frame
	if absf(cart.position.x - site.x) >= 0.25 or not _scout_untouched(scene):
		_fail("Normal drive failed to reach a stopped frontage with untouched Scout")
		return

	var before := Sensor.optical_pose(cart.global_position, scene.get("_pitch_deg"), scene.get("_yaw_deg"))
	var cancelled: RefCounted = source.arm_shutter(before, frontage[0])
	if cancelled == null or not source.cancel_shutter(cancelled) or source.finish_render(cancelled, null) != null:
		_fail("Cancelled setup could access a frame")
		return
	var failed: RefCounted = source.arm_shutter(before, frontage[0])
	if failed == null or source.finish_render(failed, null) != null or source.cancel_shutter(failed):
		_fail("Missing frame did not consume its lease")
		return

	var first := await _expose(scene, source, before, site, frontage[0])
	await _tap(KEY_E)
	var aimed := Sensor.optical_pose(cart.global_position, scene.get("_pitch_deg"), scene.get("_yaw_deg"))
	var second := await _expose(scene, source, aimed, site, frontage[0])
	if first.is_empty() or second.is_empty() or _readbacks != 2:
		_fail("Exactly two fresh native readbacks are required")
		return
	if first.assignment_id != accepted.assignment.assignment_id or second.assignment_id != first.assignment_id \
			or first.observation_id == second.observation_id or first.raw.png == second.raw.png \
			or first.raw.metadata.pose.origin_enu_m != second.raw.metadata.pose.origin_enu_m \
			or not is_zero_approx(Sensor.enu_yaw_degrees(first.raw.metadata.pose.forward_enu)) \
			or not is_equal_approx(Sensor.enu_yaw_degrees(second.raw.metadata.pose.forward_enu), 15.0):
		_fail("At unchanged origin E did not create a separate aimed photograph")
		return
	if not _scout_untouched(scene) or FileAccess.file_exists(Store.VAULT) or DirAccess.dir_exists_absolute(Store.VAULT) \
			or DirAccess.get_files_at("user://") != user_files or DirAccess.get_directories_at("user://") != user_dirs \
			or DirAccess.get_directories_at(disposable.get_current_dir()) != PackedStringArray(["test-slot"]) \
			or DirAccess.get_files_at(slot_path) != PackedStringArray([Start.COMMITTED]) \
			or FileAccess.get_sha256(committed_path) != committed_hash:
		_fail("Renderer witness touched Scout, local user data or the isolated start record")
		return
	print("GSA_OTA_HIST01_ASSIGNMENT_RENDER_PASS 2")
	if not _commit_and_reopen(source, slot, slot_path, [first, second]) or _readbacks != 2 \
			or not _scout_untouched(scene) or FileAccess.file_exists(Store.VAULT) or DirAccess.dir_exists_absolute(Store.VAULT) \
			or DirAccess.get_files_at("user://") != user_files or DirAccess.get_directories_at("user://") != user_dirs \
			or DirAccess.get_files_at(slot_path) != PackedStringArray([Start.COMMITTED]) \
			or FileAccess.get_sha256(committed_path) != committed_hash:
		_fail("Disposable assignment commit/reopen lost the original frames or touched Scout/start data")
		return
	print("GSA_OTA_HIST01_ASSIGNMENT_RENDER_COMMIT_PASS 2")
	quit()


func _commit_and_reopen(source: RefCounted, slot: RefCounted, slot_path: String, frames: Array) -> bool:
	# Retain just the two issued objects. Their dictionaries are here only for
	# comparison; no decoded/new frame or Scout image enters custody.
	if _observations.size() != 2:
		return false
	var pending: RefCounted = source.prepare_pending_batch(_observations)
	var storage := DirAccess.create_temp("ota-assignment-render-commit")
	if pending == null or storage == null or Commit.inspect(slot, storage) != {"outcome": "available"}:
		return false
	var sealed: Dictionary = pending.snapshot()
	if sealed.state != "pending_unprotected" or sealed.observations != frames:
		return false
	var published: Dictionary = Commit.commit(slot, pending, storage)
	if published.get("outcome") != "protected" or published.get("payload") != sealed:
		return false
	var registration: Dictionary = published.registration
	if registration.assignment_id != sealed.assignment_id or registration.variant != sealed.variant \
			or registration.mission != sealed.mission or registration.contract != sealed.contract \
			or registration.observation_ids != [frames[0].observation_id, frames[1].observation_id]:
		return false
	var path := storage.get_current_dir().path_join(sealed.assignment_id)
	var terminal := path.path_join(Commit.TERMINAL)
	var digest := FileAccess.get_sha256(terminal)
	var fresh := DirAccess.open(storage.get_current_dir())
	var fresh_slot := Start.open_slot(slot_path, sealed.variant)
	var reopened := Commit.inspect(fresh_slot, fresh)
	var retry := Commit.commit(fresh_slot, pending, fresh)
	return not digest.is_empty() and reopened == published \
		and retry == {"outcome": "already_protected", "payload": sealed, "registration": registration} \
		and FileAccess.get_sha256(terminal) == digest \
		and DirAccess.get_files_at(path) == PackedStringArray([Commit.TERMINAL]) \
		and storage.get_directories() == PackedStringArray([sealed.assignment_id]) \
		and storage.get_files().is_empty()


func _expose(scene: Node3D, source: RefCounted, pose: Transform3D, frontage: Vector3, id: String) -> Dictionary:
	var lease: RefCounted = source.arm_shutter(pose, id)
	if lease == null or source.arm_shutter(pose, id) != null:
		return {}
	# Mirror Recon's existing native pinhole setup with the shared optical
	# constants and the actual World3D. A new viewport has no old photo to reuse.
	var viewport := SubViewport.new()
	viewport.size = Sensor.IMAGE_SIZE
	viewport.world_3d = scene.get_world_3d()
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(viewport)
	var optic := Camera3D.new()
	optic.keep_aspect = Camera3D.KEEP_HEIGHT
	optic.fov = Sensor.FOV_Y_DEG
	optic.cull_mask = 1 # Same world-only layer as Recon, not its cart/markers.
	viewport.add_child(optic)
	optic.global_transform = pose
	optic.make_current()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_instance_valid(scene) or current_scene != scene or not is_instance_valid(viewport):
		source.cancel_shutter(lease)
		if is_instance_valid(viewport):
			viewport.queue_free()
		return {}
	var image := viewport.get_texture().get_image()
	_readbacks += 1
	var wall := optic.unproject_position(frontage + Vector3(-0.65, 0.8, -0.05))
	var window := optic.unproject_position(frontage + Vector3(-2.0, 0.96, 0.09))
	viewport.queue_free()
	var observation: RefCounted = source.finish_render(lease, image)
	if observation == null or source.finish_render(lease, image) != null:
		return {}
	var receipt: Dictionary = observation.snapshot()
	var m: Dictionary = receipt.raw.metadata
	if receipt.raw.png != image.save_png_to_buffer() or m.pose != Sensor.pose_in_enu(pose) \
			or m.intrinsics_px != Sensor.optics() or m.intended_frontage != id \
			or m.privacy_status != "not_evaluated" or m.qc_status != "not_evaluated" \
			or not _facade_pixels(image, wall, window):
		return {}
	_observations.append(observation)
	return receipt


func _facade_pixels(image: Image, wall: Vector2, window: Vector2) -> bool:
	var image_rect := Rect2(Vector2.ZERO, Vector2(Sensor.IMAGE_SIZE))
	return image_rect.has_point(wall) and image_rect.has_point(window) \
		and image.get_pixelv(Vector2i(wall)).get_luminance() \
			> image.get_pixelv(Vector2i(window)).get_luminance() + 0.08


func _scout_untouched(scene: Node3D) -> bool:
	return scene.camera_observation().is_empty() and scene.photo_support_at(0).is_empty() \
		and scene.get_node("HUD/CaptureCount").text == "Raw photos: 0" \
		and scene.get_node("HUD/Register").text == "Recon visits: 0 / 20" \
		and not scene.get_node("HUD/PhotoPreview").visible \
		and not scene.get_node("HUD/CustodyView").visible


func _wait_for(path: String) -> bool:
	for tick in range(15):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _tap(code: Key) -> void:
	_key(code, true)
	await process_frame
	_key(code, false)
	await process_frame


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
