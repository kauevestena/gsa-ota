extends SceneTree
## Exercises the actual recon scene in both modes. The geometry proof runs
## without granting observations; the native arm uses real successful shutters.

const PairRenderLease := preload("res://campaign/hist_01_pair_render_lease.gd")
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const Support := preload("res://campaign/hist_01_photo_support.gd")
const ReferenceProjection := preload("res://science/camera_kernel.gd")
const TITLE := "res://Title.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"
var _summary_render_checked := false


func _initialize() -> void:
	_run.call_deferred()


func _review_calibration(witness: RefCounted, pose: Transform3D) -> bool:
	var k := Sensor.optics()
	k.k1 = -0.14
	k.k2 = 0.035
	k.cx += 12.0
	# South facade center is (20, 2.5, -5) for the witness.
	var camera_point := pose.affine_inverse() * Vector3(20.0, 2.5, -5.0)
	var reference := ReferenceProjection.project(k, [camera_point.x, -camera_point.y, -camera_point.z])
	var visible: Array[Dictionary] = witness.visible_facades(pose, k)
	if visible.size() != 1 or not reference.has("pixel") or visible[0].center_px != Vector2(reference.pixel[0], reference.pixel[1]):
		return false
	var valid: Dictionary = witness.receipt("calibration-boundary", pose, k)
	if valid.candidate_cell_ids.is_empty():
		return false
	for bad: Dictionary in [{}, {"fx": INF}, {"fx": -1}, {"cy": NAN}, {"k1": "not numeric"}]:
		var invalid := k.duplicate() if not bad.is_empty() else {}
		invalid.merge(bad, true)
		var receipt: Dictionary = witness.receipt("calibration-boundary", pose, invalid)
		if not witness.visible_facades(pose, invalid).is_empty() or not receipt.candidate_cell_ids.is_empty() or \
				not receipt.projected_min_side_px.is_empty() or receipt.capture_id != valid.capture_id or \
				receipt.photo_validity != valid.photo_validity:
			return false
	print("GSA_OTA_HIST01_REVIEW_CALIBRATION_PASS")
	return true


func _run() -> void:
	if not _lease_ownership():
		_fail("Pair render leases did not restore the inherited viewport policy")
		return
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		_fail("No normal title")
		return
	for i in range(3):
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("No story briefing")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		_fail("No live recon scene")
		return

	var support: RefCounted = current_scene.get("_photo_support")
	var red: Dictionary = support.receipt("geometry-only", Sensor.optical_pose(Vector3(18.6, 0, 0)), Sensor.optics())
	var center: Dictionary = support.receipt("geometry-only", Sensor.optical_pose(Vector3(20.0, 0, 0)), Sensor.optics())
	var up: Dictionary = support.receipt("geometry-only", Sensor.optical_pose(Vector3(20.0, 0, 0), 26.0), Sensor.optics())
	var blocked: String = support.first_blocker(Vector3(24.0, 1.45, 0.0), Vector3(24.0, 1.45, -5.05), "facade_01")
	var clear: String = support.first_blocker(Vector3(23.6, 1.45, 0.0), Vector3(23.6, 1.45, -5.05), "facade_01")
	if support.surface_count() != 20 or not _strip(red, 3) or not _strip(center, 4) or not _strip(up, 0) \
			or blocked != "street_lamp_01" or not clear.is_empty() or not _planned_stops(support):
		_fail("Actual render layout/projection failed: %s %s %s / %s %s" % [red, center, up, blocked, clear])
		return
	var witness := Support.new()
	var pose := Sensor.optical_pose(Vector3(20, 0, 0))
	witness.add_rendered_wall("only", AABB(Vector3(15, 0, -12), Vector3(10, 5, 7)), 0.12)
	if not _review_calibration(witness, pose):
		_fail("Known projection must preserve custom calibration and invalid-input behavior")
		return
	if witness.visible_facades(pose, Sensor.optics()).is_empty():
		_fail("Clear synthetic visibility control is empty")
		return
	witness.add_rendered_box(AABB(Vector3(15, 0, -2.9), Vector3(10, 5, 0.4)), "", "opaque screen")
	if not witness.visible_facades(pose, Sensor.optics()).is_empty():
		_fail("Fully blocked geometry produced a false semantic ID")
		return
	if not _mixed_optic_pose():
		_fail("Combined yaw and pitch do not preserve the correct ENU frame")
		return
	print("GSA_OTA_HIST01_REAL_SUPPORT_GEOMETRY_PASS")

	var preview: Control = current_scene.get_node("HUD/PhotoPreview")
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	await _tap(KEY_C)
	if not current_scene.photo_support_at(0).is_empty() or preview.visible:
		_fail("A shutter far from the target created evidence")
		return
	await _drive(54)
	await _tap(KEY_SPACE)
	if not await _summary_is(0, []) or not current_scene.photo_support_at(0).is_empty() \
			or current_scene.get_node("HUD/Register").text != "Recon visits: 1 / 20":
		_fail("Recon credited photo evidence")
		return
	if DisplayServer.get_name() == "headless":
		await _tap(KEY_C)
		if not current_scene.camera_observation().is_empty() or not current_scene.photo_support_at(0).is_empty():
			_fail("No rendered photo should mean no evidence receipt")
			return
		if not await _paved_bounds():
			_fail("Setback crossed the safe lane or drifted along the facades")
			return
		print("GSA_OTA_HIST01_PAVED_SETBACK_PASS")
		quit()
		return

	var counts := [3, 3, 4, 0]
	var unique_counts := [3, 3, 4, 4]
	var saved := []
	var previous_capture_texture: Texture2D
	for i in range(4):
		if i == 2:
			await _drive(21)
		elif i == 3:
			await _tap(KEY_T)
		await _tap(KEY_C)
		for tick in range(15):
			if preview.visible:
				break
			await process_frame
		var receipt: Dictionary = current_scene.photo_support_at(i)
		var photo: Dictionary = current_scene.camera_observation_at(i)
		if not preview.visible or photo.is_empty() or receipt.is_empty() \
				or receipt.capture_id != photo.metadata.capture_id or not _strip(receipt, counts[i]) \
				or photo.metadata.has("candidate_cell_ids") or photo.metadata.qc_status != "not_evaluated":
			_fail("Real photo/candidate association failed at shutter %d: %s" % [i, receipt])
			return
		if _ids(receipt) != ["facade_01"] or photo.metadata.has("simulated_visible_facades") \
				or receipt.facade_visibility_profile != Support.FACADE_VISIBILITY_PROFILE \
				or not preview.get_node("VisibleFacades").text.contains("facade_01"):
			_fail("Semantic identity did not match the near/upper actual image: %s" % receipt)
			return
		saved.append(receipt.duplicate(true))
		receipt.candidate_cell_ids.clear()
		if current_scene.photo_support_at(i) != saved[i]:
			_fail("A caller can mutate the stored receipt")
			return
		var capture_texture: Texture2D=preview.get_node("Image").texture
		if i == 1 and (capture_texture == null or capture_texture != previous_capture_texture):
			_fail("An identical native retake allocated another preview texture")
			return
		if i > 1 and capture_texture == previous_capture_texture:
			_fail("A changed native shot reused the previous preview texture")
			return
		previous_capture_texture = capture_texture
		await _tap(KEY_ESCAPE)
		if i == 1:
			var first: Dictionary = current_scene.camera_observation_at(0)
			if first.png != photo.png or first.metadata.capture_id == photo.metadata.capture_id:
				_fail("Stationary retake did not get a distinct ID for the same pixels")
				return
		if not await _summary_is(unique_counts[i], ["facade_01"]) \
				or current_scene.camera_observation_at(i) != photo:
			_fail("Opening the live framing summary changed a raw record or miscounted shot %d" % i)
			return
	print("GSA_OTA_SCOUT_RAW_RETAKE_TEXTURE_PASS 1 2")
	# Reopen the exact same latest live photo twice, then navigate to
	# two previous images. The display may reuse a texture only when both
	# its actual PNG pixels and its same-shot receipt still match.
	for repeat in range(2):
		await _tap(KEY_R)
		if not _review_matches(preview, current_scene.camera_observation_at(3), 0):
			_fail("Reopening the same live photo mismatched its image or receipt")
			return
		await _tap(KEY_ESCAPE)
	await _tap(KEY_R)
	var latest_texture: Texture2D = preview.get_node("Image").texture
	var latest_pixels := await _rendered_pixels()
	await _tap(KEY_LEFT)
	var neighbor_texture: Texture2D = preview.get_node("Image").texture
	if latest_texture == neighbor_texture or current_scene.get("_prior_preview_texture") != latest_texture:
		_fail("A different capture must keep its own texture and exactly one previous slot")
		return
	await _tap(KEY_RIGHT)
	if preview.get_node("Image").texture != latest_texture or await _rendered_pixels() != latest_pixels \
			or current_scene.get("_prior_preview_texture") != neighbor_texture:
		_fail("Revisiting the previous live photo changed its texture, pixels or receipt")
		return
	await _tap(KEY_LEFT)
	if preview.get_node("Image").texture != neighbor_texture or not _review_matches(preview, current_scene.camera_observation_at(2), 4):
		_fail("Review did not show the recentered photo's image and unchanged receipt")
		return
	await _tap(KEY_LEFT)
	if not _review_matches(preview, current_scene.camera_observation_at(0), 3):
		_fail("Review did not show the clipped photo's image and unchanged receipt")
		return
	if current_scene.get("_prior_preview_texture") != neighbor_texture:
		_fail("The earlier texture must be evicted when selection moves to another neighbor")
		return
	await _tap(KEY_ESCAPE)
	if current_scene.get("_prior_preview_texture") != null or current_scene.get("_prior_preview_index") != -1:
		_fail("Closing Scout review retained its extra preview texture")
		return
	print("GSA_OTA_HIST01_SCOUT_PRIOR_PREVIEW_PASS")
	for i in range(4):
		if current_scene.photo_support_at(i) != saved[i]:
			_fail("Closing review changed a receipt")
			return
	if current_scene.get_node("HUD/Register").text != "Recon visits: 1 / 20" \
			or current_scene.get_node("HUD/CaptureCount").text != "Raw photos: 4" \
			or DirAccess.get_files_at("user://") != files or DirAccess.get_directories_at("user://") != directories:
		_fail("Review changed counts or wrote to local custody")
		return
	if not await _native_setback(preview, saved[0]):
		_fail("Native backing off did not recover framing at smaller pixel scale")
		return
	# Proof across a second real frontage, then new visit session with a
	# previously protected batch. Neither a browse nor a fresh roll imports it.
	await _drive(171)
	await _tap(KEY_C)
	for tick in range(15):
		if preview.visible:
			break
		await process_frame
	var other: Dictionary = current_scene.photo_support_at(5)
	if not preview.visible or other.is_empty() or other.candidate_cell_ids.size() != 4:
		_fail("Second frontage did not make an actual wide lower-strip receipt")
		return
	await _tap(KEY_ESCAPE)
	if not await _summary_is(8, ["facade_01", "facade_02"]) \
			or DirAccess.get_files_at("user://") != files or DirAccess.get_directories_at("user://") != directories:
		_fail("Current-roll union failed across frontages or wrote to custody")
		return
	if not await _native_adjacent_facade(preview):
		_fail("Wide photo did not establish independently visible adjacent facade")
		return
	if not await _native_reaim(preview):
		_fail("Stopped optical yaw did not recover a specific clipped cell and restore centered capture")
		return
	if not await _native_pair_compare(preview):
		_fail("Live pair comparison changed data or confused a yaw retake with translation")
		return
	await _tap(KEY_U)
	if not current_scene.get_node("HUD/Status").text.contains("protected"):
		_fail("Explicit local copy did not protect the roll")
		return
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BRIEFING):
		_fail("Couldn't leave the cart after protecting")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON) or not await _summary_is(0, []):
		_fail("A fresh cart session inherited prior live framing")
		return
	await _tap(KEY_O)
	if not current_scene.get_node("HUD/CustodyView").visible:
		_fail("Previously protected copy not visible")
		return
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	for i in range(8):
		await _tap(KEY_RIGHT)
	if not desk.get_node("Caption").text.contains("15° E · level"):
		_fail("Protected view did not describe the stored yaw independently of live aim")
		return
	var protected_image: Texture2D = desk.get_node("Image").texture
	var protected_caption: String = desk.get_node("Caption").text
	if not root.disable_3d or protected_image == null:
		_fail("The opaque protected gallery must own the covered world draw")
		return
	await _tap(KEY_P)
	if current_scene.get_node("HUD/PhotoPair").visible or not desk.visible or not root.disable_3d \
			or desk.get_node("Image").texture != protected_image or desk.get_node("Caption").text != protected_caption:
		_fail("Live photo comparison changed the protected gallery or its draw scope")
		return
	await _tap(KEY_F)
	if current_scene.get_node("HUD/RollSummary").visible or not desk.visible or not root.disable_3d:
		_fail("Live summary replaced the protected album or its draw scope")
		return
	await _tap(KEY_ESCAPE)
	if desk.visible or root.disable_3d:
		_fail("Closing the protected gallery did not restore the visible world")
		return
	if not await _summary_is(0, []):
		_fail("Reading an album populated the live summary")
		return
	print("GSA_OTA_HIST01_LIVE_ROLL_FRAMING_PASS 3 3 4 4 8 0")
	print("GSA_OTA_HIST01_REAL_SHUTTER_SUPPORT_PASS 3 4 0")
	print("GSA_OTA_HIST01_NATIVE_SETBACK_PASS")
	print("GSA_OTA_HIST01_SEMANTIC_FACADES_PASS upper=01 lower=0 intended=01 visible=01,02")
	print("GSA_OTA_HIST01_NATIVE_YAW_PASS 3 4 3")
	if not await _native_pair_teardown():
		_fail("A forced scene exit left the paired view's viewport lease active")
		return
	print("GSA_OTA_HIST01_PAIR_COMPARE_PASS zero_yaw nonzero_south")
	print("GSA_OTA_HIST01_PAIR_REFERENCE_REUSE_PASS")
	print("GSA_OTA_HIST01_PAIR_RENDER_SCOPE_PASS")
	quit()


func _native_pair_compare(preview: Control) -> bool:
	var pair: ColorRect = current_scene.get_node("HUD/PhotoPair")
	var cart: Node3D = current_scene.get_node("Cart")
	var initial := cart.position
	var reference: Dictionary = current_scene.camera_observation_at(7)
	var aimed: Dictionary = current_scene.camera_observation_at(8)
	await _drive(45, KEY_S)
	var displacement_m := cart.position.z - initial.z
	await _tap(KEY_C)
	for tick in range(15):
		if preview.visible:
			break
		await process_frame
	if not preview.visible or displacement_m < 2.95 or displacement_m > 3.3 \
			or not await _photo_pixels_and_coverage(preview):
		return false
	var translated: Dictionary = current_scene.camera_observation_at(10)
	for i in range(3):
		await _tap(KEY_LEFT)
	await _tap(KEY_P)
	if pair.visible or not preview.get_node("Footer").text.contains("clear reference"):
		return false
	await _tap(KEY_P)
	if pair.visible or not preview.get_node("Footer").text.contains("set pair reference"):
		return false
	var ref_texture: Texture2D = preview.get_node("Image").texture
	await _tap(KEY_P)
	if current_scene.get("_pair_reference_texture") != ref_texture:
		return false
	await _tap(KEY_RIGHT)
	var expected_preview := await _rendered_pixels()
	await _tap(KEY_LEFT)
	if preview.get_node("Image").texture != ref_texture:
		return false
	await _tap(KEY_RIGHT)
	if await _rendered_pixels() != expected_preview:
		return false
	print("GSA_OTA_HIST01_PINNED_BROWSE_REUSE_PASS")
	await _tap(KEY_P)
	if not root.disable_3d or not await _paired_pixels_and_coverage(pair) \
			or pair.get_node("ReferenceImage").texture != ref_texture \
			or not _pair_images(pair, reference, aimed) or reference.png == aimed.png \
			or reference.metadata.pose.origin_enu_m != aimed.metadata.pose.origin_enu_m \
			or pair.get_node("Separation").text != "Simulated optical-center separation: 0.000 m" \
			or not pair.get_node("Meaning").text.begins_with("Same optical center"):
		return false
	var parked := cart.position
	_key(KEY_S, true)
	await _tap(KEY_P)
	await physics_frame
	_key(KEY_S, false)
	if cart.position != parked or not _pair_released(pair) or not root.disable_3d \
			or await _rendered_pixels() != expected_preview:
		return false
	await _tap(KEY_RIGHT)
	await _tap(KEY_RIGHT)
	await _tap(KEY_P)
	var signed := "E +0.000 m    N %+.3f m    U +0.000 m" % -displacement_m
	if not _pair_images(pair, reference, translated) \
			or pair.get_node("ReferenceImage").texture != ref_texture \
			or not pair.get_node("Displacement").text.ends_with(signed) \
			or pair.get_node("Separation").text != ("Simulated optical-center separation: %.3f m" % displacement_m) \
			or not pair.get_node("Meaning").text.begins_with("Different optical centers"):
		return false
	await _tap(KEY_ESCAPE)
	if not _pair_released(pair) or not preview.visible or not root.disable_3d:
		return false
	await _tap(KEY_ESCAPE)
	var first_revealed := await _rendered_pixels()
	await _tap(KEY_R)
	if pair.visible or not root.disable_3d or not preview.get_node("Footer").text.contains("set pair reference") \
			or current_scene.get("_pair_reference_texture") != null:
		return false
	await _tap(KEY_P)
	await _tap(KEY_P)
	if current_scene.get("_pair_reference_texture") != null:
		return false
	await _tap(KEY_ESCAPE)
	if root.disable_3d or await _rendered_pixels() != first_revealed:
		return false
	print("PAIR_NATIVE_BASELINE %.3f m south; same-station yaw 0.000 m" % displacement_m)
	return current_scene.camera_observation_at(7) == reference \
		and current_scene.camera_observation_at(8) == aimed \
		and current_scene.camera_observation_at(10) == translated


func _lease_ownership() -> bool:
	var viewport := SubViewport.new()
	var older := PairRenderLease.new()
	var newer := PairRenderLease.new()
	older.acquire(viewport)
	newer.acquire(viewport)
	older.release()
	var ok := viewport.disable_3d
	newer.release()
	ok = ok and not viewport.disable_3d
	# The inherited true flag belongs to someone else.
	viewport.disable_3d = true
	older.acquire(viewport)
	newer.acquire(viewport)
	newer.release()
	ok = ok and viewport.disable_3d
	older.release()
	ok = ok and viewport.disable_3d
	viewport.free()
	return ok


func _rendered_pixels() -> PackedByteArray:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_data()


func _photo_pixels_and_coverage(preview: ColorRect) -> bool:
	if not root.disable_3d:
		return false
	var covered := await _rendered_pixels()
	current_scene.get("_recon_overlay_draw_lease").release()
	if root.disable_3d or covered.is_empty() or await _rendered_pixels() != covered:
		return false
	current_scene._sync_recon_overlay_draw()
	var full_size := preview.size
	preview.size.x -= 48.0
	if root.disable_3d:
		return false
	preview.size = full_size
	if not root.disable_3d or await _rendered_pixels() != covered:
		return false
	print("GSA_OTA_HIST01_PREVIEW_RENDER_SCOPE_PASS")
	return true


func _paired_pixels_and_coverage(pair: ColorRect) -> bool:
	var suppressed := await _rendered_pixels()
	# Test-only stock control on the same camera and samples. Do not change
	# panel pixels while comparing the two render policies.
	current_scene.get("_recon_overlay_draw_lease").release()
	if root.disable_3d or await _rendered_pixels() != suppressed:
		return false
	current_scene._sync_recon_overlay_draw()
	if not root.disable_3d:
		return false
	# Test-only partial coverage, followed by a real item-rect resize signal.
	var full := pair.size
	pair.size.x -= 48.0
	if root.disable_3d:
		return false
	pair.size = full
	return not suppressed.is_empty() and root.disable_3d and await _rendered_pixels() == suppressed


func _native_pair_teardown() -> bool:
	# Use the live route to open a pair, then exercise an externally requested
	# scene change while the modal still owns the root lease.
	await _drive(75)
	await _tap(KEY_T)
	var preview: Control = current_scene.get_node("HUD/PhotoPreview")
	for i in range(2):
		await _tap(KEY_C)
		for tick in range(15):
			if preview.visible:
				break
			await process_frame
		if not preview.visible or current_scene.camera_observation_at(i).is_empty():
			return false
		if i == 0:
			var tilted: Dictionary = current_scene.camera_observation_at(0)
			await _tap(KEY_ESCAPE)
			await _tap(KEY_F)
			var summary := current_scene.get_node("HUD/RollSummary") as Control
			if not summary.visible or summary.get_node("Count").text != "Unique candidate cells: 0" \
					or summary.get_node("Visibility").text != "Simulated visible facades: 1 · No complete cells: 01" \
					or current_scene.camera_observation_at(0) != tilted:
				return false
			print("GSA_OTA_HIST01_VISIBLE_WITHOUT_CELLS_PASS")
			await _tap(KEY_ESCAPE)
			await _tap(KEY_T)
			await _tap(KEY_E)
	await _tap(KEY_LEFT)
	await _tap(KEY_P)
	await _tap(KEY_RIGHT)
	await _tap(KEY_P)
	if not root.disable_3d or not current_scene.get_node("HUD/PhotoPair").visible \
			or change_scene_to_file(BRIEFING) != OK or not await _wait_for(BRIEFING):
		return false
	return not root.disable_3d


func _pair_released(pair: Control) -> bool:
	return not pair.visible and pair.get_node("ReferenceImage").texture == null \
		and pair.get_node("CompareImage").texture == null


func _pair_images(pair: Control, reference: Dictionary, compared: Dictionary) -> bool:
	if not pair.visible or not pair.get_node("ReferenceId").text.ends_with(reference.metadata.capture_id.right(4)) \
			or not pair.get_node("CompareId").text.ends_with(compared.metadata.capture_id.right(4)):
		return false
	var ref_image := Image.new()
	var compare_image := Image.new()
	if ref_image.load_png_from_buffer(reference.png) != OK or compare_image.load_png_from_buffer(compared.png) != OK:
		return false
	return pair.get_node("ReferenceImage").texture.get_image().get_data() == ref_image.get_data() \
		and pair.get_node("CompareImage").texture.get_image().get_data() == compare_image.get_data()


func _mixed_optic_pose() -> bool:
	var cart := Vector3(18.6, 0, 1.0)
	var heading := deg_to_rad(15.0)
	var pitch := deg_to_rad(26.0)
	var centered := Sensor.optical_pose(cart, 26.0)
	for direction in [-1.0, 1.0]:
		var oriented := Sensor.optical_pose(cart, 26.0, direction * 15.0)
		if oriented.origin != centered.origin or not is_equal_approx(oriented.basis.determinant(), 1.0):
			return false
		var enu := Sensor.pose_in_enu(oriented)
		var f: Array = enu.forward_enu
		var r: Array = enu.right_enu
		var d: Array = enu.down_enu
		var expected := Vector3(direction * sin(heading) * cos(pitch), cos(heading) * cos(pitch), sin(pitch))
		if not Vector3(f[0], f[1], f[2]).is_equal_approx(expected) \
				or not Vector3(r[0], r[1], r[2]).cross(Vector3(d[0], d[1], d[2])).is_equal_approx(expected) \
				or not is_equal_approx(Sensor.enu_yaw_degrees(f), direction * 15.0):
			return false
	return true


func _native_reaim(preview: Control) -> bool:
	# Back at the exact same stopped station for all three renders.
	await _drive(150, KEY_W)
	await _drive(21, KEY_A)
	_key(KEY_A, true)
	await _tap(KEY_E)
	_key(KEY_A, false)
	if current_scene.get("_yaw_deg") != 0.0 \
			or not current_scene.get_node("HUD/Status").text.contains("Stop the cart"):
		return false
	# Verify bounds for both signs and then recenter.
	await _tap(KEY_Q)
	await _tap(KEY_Q)
	if current_scene.get("_yaw_deg") != -15.0:
		return false
	await _tap(KEY_E)
	var shots := []
	for i in range(3):
		if i == 1:
			await _tap(KEY_E)
			await _tap(KEY_E)
		elif i == 2:
			await _tap(KEY_Q)
		await _tap(KEY_C)
		for tick in range(15):
			if preview.visible:
				break
			await process_frame
		var photo: Dictionary = current_scene.camera_observation_at(7 + i)
		var receipt: Dictionary = current_scene.photo_support_at(7 + i)
		var want := 4 if i == 1 else 3
		if not preview.visible or photo.is_empty() or not _strip(receipt, want):
			printerr("Yaw capture ", i, ": ", receipt)
			return false
		if i == 1 and (not preview.get_node("Calibration").text.contains("15° east of N") \
				or not is_equal_approx(Sensor.enu_yaw_degrees(photo.metadata.pose.forward_enu), 15.0)):
			return false
		shots.append(photo)
		# Q/E must not change current or saved aim inside a photo modal.
		var aim: float = current_scene.get("_yaw_deg")
		await _tap(KEY_Q)
		await _tap(KEY_E)
		if current_scene.get("_yaw_deg") != aim:
			return false
		await _tap(KEY_ESCAPE)
	var encoding = current_scene.get("_roll")._recent_encoding
	if encoding._bytes != shots[0].png or encoding._prior_bytes != shots[1].png:
		return false
	print("GSA_OTA_HIST01_ALTERNATING_RETAKE_PASS")
	var aimed: Dictionary = shots[1]
	var original: Dictionary = shots[0]
	if shots[2].png != original.png or shots[2].metadata.pose != original.metadata.pose \
			or aimed.png == original.png or aimed.metadata.pose.origin_enu_m != original.metadata.pose.origin_enu_m \
			or aimed.metadata.intrinsics_px != original.metadata.intrinsics_px \
			or aimed.metadata.intended_frontage != original.metadata.intended_frontage \
			or current_scene.camera_observation_at(7) != original:
		return false
	await _tap(KEY_R)
	await _tap(KEY_LEFT)
	if not preview.get_node("Calibration").text.contains("15° east of N"):
		return false
	await _tap(KEY_ESCAPE)
	return current_scene.get("_yaw_deg") == 0.0 and current_scene.camera_observation_at(8) == aimed


func _ids(receipt: Dictionary) -> Array:
	var ids := []
	for item: Dictionary in receipt.get("simulated_visible_facades", []):
		ids.append(item.id)
	return ids


func _native_adjacent_facade(preview: Control) -> bool:
	await _drive(150, KEY_A)
	await _drive(135, KEY_S)
	await _tap(KEY_C)
	for tick in range(15):
		if preview.visible:
			break
		await process_frame
	var photo: Dictionary = current_scene.camera_observation_at(6)
	var receipt: Dictionary = current_scene.photo_support_at(6)
	if not preview.visible or photo.is_empty() or photo.metadata.intended_frontage != "facade_01" \
			or _ids(receipt) != ["facade_01", "facade_02"] or photo.metadata.has("simulated_visible_facades"):
		printerr("Wide semantic visibility: ", receipt)
		return false
	var adjacent: Dictionary = receipt.simulated_visible_facades[1]
	if adjacent.clear_rays != 3 or adjacent.center_px.x < 610.0 or adjacent.center_px.x >= 640.0 \
			or not preview.get_node("VisibleFacades").text.contains("facade_01, facade_02"):
		return false
	await _tap(KEY_ESCAPE)
	await _tap(KEY_R)
	if not preview.visible or not preview.get_node("VisibleFacades").text.contains("facade_01, facade_02"):
		return false
	await _tap(KEY_ESCAPE)
	return current_scene.photo_support_at(6) == receipt and current_scene.camera_observation_at(6) == photo


func _summary_is(count: int, groups: Array) -> bool:
	var summary := current_scene.get_node("HUD/RollSummary") as Control
	var data: Dictionary = current_scene.current_roll_framing()
	# Returned summaries must not let a caller alter the live F screen's
	# coverage or visibility list, even when the roll is still empty.
	var outside: Dictionary = current_scene.current_roll_framing()
	outside.candidate_cell_ids.append("not-a-survey-cell")
	outside.frontages_with_candidates.append("not-a-frontage")
	var visible: Array = current_scene.current_roll_visible_facades()
	visible.append("not-a-visible-facade")
	if current_scene.current_roll_framing() != data or current_scene.current_roll_visible_facades() != groups:
		return false
	var cart: Node3D = current_scene.get_node("Cart")
	var parked := cart.position
	await _tap(KEY_F)
	if not summary.visible or summary.get_node("Count").text != "Unique candidate cells: %d" % count \
			or data.frontages_with_candidates != groups or data.candidate_cell_ids.size() != count \
			or current_scene.current_roll_visible_facades() != groups \
			or summary.get_node("Visibility").text != "Simulated visible facades: %d" % groups.size():
		return false
	if not root.disable_3d:
		return false
	if DisplayServer.get_name() != "headless" and not _summary_render_checked:
		if not await _roll_summary_render_scope(summary):
			return false
		_summary_render_checked = true
	var group_label: String = summary.get_node("FrontageIds").text
	if (groups.is_empty() and group_label.contains("facade_")) \
			or (not groups.is_empty() and group_label != "     ".join(groups)):
		return false
	# While the summary has control, W and S never move the cart. A held
	# S cannot start driving after F closes it, either.
	_key(KEY_S, true)
	await _tap(KEY_F)
	await physics_frame
	_key(KEY_S, false)
	await physics_frame
	return not summary.visible and not root.disable_3d \
		and cart.position == parked and current_scene.current_roll_framing() == data


func _roll_summary_render_scope(summary: Control) -> bool:
	var covered := await _rendered_pixels()
	current_scene.get("_recon_overlay_draw_lease").release()
	if root.disable_3d or covered.is_empty() or await _rendered_pixels() != covered:
		return false
	current_scene._sync_recon_overlay_draw()
	if not root.disable_3d:
		return false
	var full_size := summary.size
	summary.size.x -= 48.0
	if root.disable_3d:
		return false
	summary.size = full_size
	if not root.disable_3d or await _rendered_pixels() != covered:
		return false
	print("GSA_OTA_HIST01_ROLL_SUMMARY_RENDER_SCOPE_PASS")
	return true


func _paved_bounds() -> bool:
	var cart: Node3D = current_scene.get_node("Cart")
	var original := cart.position
	await _drive(150, KEY_S)
	if absf(cart.position.z - 6.0) > 0.00001 or cart.position.x != original.x:
		return false
	await _drive(150, KEY_W)
	return cart.position == original


func _native_setback(preview: Control, original_receipt: Dictionary) -> bool:
	# Same off-centred frontage/stop as the first photo. Only the real
	# northing of the cart changes before the second level observation.
	var near: Dictionary = current_scene.camera_observation_at(0)
	await _tap(KEY_T)
	await _drive(21, KEY_A)
	_key(KEY_S, true)
	await _tap(KEY_C)
	_key(KEY_S, false)
	if not current_scene.camera_observation_at(4).is_empty() or not current_scene.photo_support_at(4).is_empty():
		return false
	await _drive(45, KEY_S)
	await _tap(KEY_C)
	for tick in range(15):
		if preview.visible:
			break
		await process_frame
	var far: Dictionary = current_scene.camera_observation_at(4)
	var receipt: Dictionary = current_scene.photo_support_at(4)
	if not preview.visible or far.is_empty() or not _strip(receipt, 4):
		return false
	var before: Dictionary = near.metadata
	var after: Dictionary = far.metadata
	var first: Array = before.pose.origin_enu_m
	var second: Array = after.pose.origin_enu_m
	var k: Dictionary = before.intrinsics_px
	var cell: String = original_receipt.candidate_cell_ids[0]
	var larger: float = original_receipt.projected_min_side_px[cell]
	var smaller: float = receipt.projected_min_side_px[cell]
	var expected_larger: float = 2.0 * k.fx / (7400005.05 - first[1])
	var expected_smaller: float = 2.0 * k.fx / (7400005.05 - second[1])
	if before.intended_frontage != after.intended_frontage or far.png == near.png \
			or before.intrinsics_px != after.intrinsics_px or before.pose.forward_enu != after.pose.forward_enu \
			or absf(second[0] - first[0]) >= 0.001 or second[2] != first[2] \
			or first[1] - second[1] < 2.95 or first[1] - second[1] > 3.3 \
			or smaller >= larger or absf(larger - expected_larger) > 0.05 or absf(smaller - expected_smaller) > 0.05 \
			or not preview.get_node("FrameCandidates").text.contains("min side"):
		return false
	var cart: Node3D = current_scene.get_node("Cart")
	var parked := cart.position
	# A held S in a modal must not become movement as that modal closes.
	_key(KEY_S, true)
	await _tap(KEY_ESCAPE)
	for tick in range(5):
		await physics_frame
	_key(KEY_S, false)
	print("HIST01_SETBACK_WIDTH %.2f px -> %.2f px at %.2f m south" % [larger, smaller, first[1] - second[1]])
	return cart.position == parked and current_scene.photo_support_at(0) == original_receipt \
		and current_scene.camera_observation_at(0) == near \
		and current_scene.get_node("HUD/Register").text == "Recon visits: 1 / 20"


func _planned_stops(support: RefCounted) -> bool:
	# Different cart positions expose different candidate totals even when
	# the same 20 facade IDs appear. These are geometry probes, not photos.
	var centered_cells := {}
	var shifted_cells := {}
	var shifted_ids := {}
	for frontage: Array in Route.FRONTAGES:
		var x := Route.local_position(frontage).x
		var centered: Dictionary = support.receipt("planned", Sensor.optical_pose(Vector3(x, 0, 0)), Sensor.optics())
		var shifted: Dictionary = support.receipt("planned", Sensor.optical_pose(Vector3(x - 1.4, 0, 0)), Sensor.optics())
		for cell: String in centered.candidate_cell_ids:
			centered_cells[cell] = true
		for cell: String in shifted.candidate_cell_ids:
			shifted_cells[cell] = true
			shifted_ids[cell.split("/")[1]] = true
	return centered_cells.size() == 80 and shifted_cells.size() == 60 and shifted_ids.size() == 20


func _review_matches(preview: Control, stored: Dictionary, count: int) -> bool:
	if not preview.visible or stored.is_empty() \
			or not preview.get_node("FrameCandidates").text.begins_with("%d framed" % count):
		return false
	var decoded := Image.new()
	if decoded.load_png_from_buffer(stored.png) != OK:
		return false
	var image: Image = preview.get_node("Image").texture.get_image()
	return image.get_size() == decoded.get_size() and image.get_data() == decoded.get_data()


func _strip(receipt: Dictionary, count: int) -> bool:
	if receipt.get("photo_validity") != "not_evaluated" or receipt.get("cell_size_m") != 2.0 \
			or receipt.get("support_profile") != Support.PROFILE \
			or not receipt.quality_eligible_cell_ids.is_empty() or receipt.candidate_cell_ids.size() != count:
		return false
	for index in range(count):
		var id := "%s/facade_01/%d" % [Support.PROFILE, index]
		if receipt.candidate_cell_ids[index] != id or receipt.projected_min_side_px.get(id, 0.0) <= 0.0:
			return false
	return true


func _wait_for(path: String) -> bool:
	for tick in range(15):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _drive(frames: int, code: Key = KEY_D) -> void:
	_key(code, true)
	for tick in range(frames):
		await physics_frame
	_key(code, false)
	await physics_frame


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
	printerr("HIST-01 support: " + message)
	quit(1)
