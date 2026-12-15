extends SceneTree
## Headless: scalar optics/ENU witness against Gate A. Rendered: real RGB/PNG,
## earned through the ordinary keyboard path, not a generated test rectangle.

const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const Optics := preload("res://science/camera_kernel.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const TITLE := "res://Title.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"
const PNG_HEADER := [137, 80, 78, 71, 13, 10, 26, 10]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _projection_witness():
		_fail("57-degree pinhole projection/ENU sign or units changed")
		return
	print("GSA_OTA_HIST01_OPTICAL_POSE_PASS")
	if DisplayServer.get_name() == "headless":
		quit()
		return
	var files := DirAccess.get_files_at("user://")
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
	var cart: Node3D = current_scene.get_node("Cart")
	var register: Label = current_scene.get_node("HUD/Register")
	var preview: Control = current_scene.get_node("HUD/PhotoPreview")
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
	if images[0] == images[1] or absf((poses[1] - poses[0]) - 10.0) > 0.1:
		_fail("Moving to the next frontage did not produce new pixels and an E baseline")
		return
	if DirAccess.get_files_at("user://") != files:
		_fail("Preview must not create a save or write the image to disk")
		return
	print("GSA_OTA_HIST01_CAMERA_RENDER_PASS 2")
	quit()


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
	printerr("HIST-01 camera: " + message)
	quit(1)
