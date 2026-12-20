extends "res://tests/street_cast_review.gd"
const Policy := preload("res://campaign/hist_11_point_view_practice.gd")
const Idle := preload("res://campaign/static_reading_panel.gd")
const BRIEFING := "res://campaign/hist_11_reference_briefing.tscn"
const PREVIEW := "res://campaign/hist_11_point_view_practice.tscn"
const CASES := "res://tests/fixtures/hist11_point_view/cases.json"


func _run() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CASES))
	if spec.suite != "hist-11-postgame-point-view/0.1.0" or spec.source_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or 			spec.switch_cases.size() != 5 or spec.refresh_cases.size() != 5:
		return _fail("Wrong original view fixture.")
	if [Policy.RADIUS_M, Policy.SPACING_M, Policy.REFRESH_DISTANCE_M, float(Policy.LIMIT)] != 			[spec.view.half_width_m, spec.view.spacing_m, spec.view.refresh_distance_m, spec.view.point_limit]:
		return _fail("Original scene sampling constants changed.")
	for row: Dictionary in spec.switch_cases:
		if Policy.visibility(row.requested, row.hist11_completed, row.filter_unlocked, row.show_survey_cloud) != row.visible:
			return _fail("Changed visibility: " + row.id)
	for row: Dictionary in spec.refresh_cases:
		var anchor: Variant = null if row.anchor_m == null else _vec(row.anchor_m)
		if Policy.needs_refresh(row.enabled, anchor, _vec(row.position_m)) != row.refresh:
			return _fail("Changed movement refresh: " + row.id)
	if Policy.needs_refresh(true, null, Vector3.INF) or Policy.needs_refresh(true, "invalid", Vector3.ZERO):
		return _fail("Invalid position refreshed the preview.")
	print("GSA_OTA_HIST11_POINT_VIEW_POLICY_PASS 10")
	change_scene_to_file(BRIEFING)
	await scene_changed
	for i in 3:
		_tap(KEY_TAB)
		await process_frame
	var focus := root.gui_get_focus_owner()
	if focus == null or focus.name != "FinalePointView":
		return _fail("Point view is not keyboard-reachable from briefing.")
	_tap(KEY_ENTER)
	await scene_changed
	if current_scene.scene_file_path != PREVIEW or root.gui_get_focus_owner().name != "Ordinary":
		return _fail("Preview did not begin in the ordinary scene.")
	var saved_mode := OS.low_processor_usage_mode
	var saved_sleep := OS.low_processor_usage_mode_sleep_usec
	var idle = current_scene.get_node_or_null("StaticReadingIdle")
	if idle == null or idle.get_script() != Idle or idle._owns:
		return _fail("Point view must not claim idle rendering in scripted checks.")
	var diagram: Control = current_scene.get_node("Center/Content/Diagram")
	var status: Label = current_scene.get_node("Center/Content/Status")
	var overlay: CheckButton = current_scene.get_node("Center/Content/Controls/Overlay")
	await process_frame
	await process_frame
	if not root.get_visible_rect().grow(-12).encloses(diagram.get_global_rect()) or not overlay.button_pressed:
		return _fail("Prepared scene is clipped or its independent overlay is missing: " + str([root.get_visible_rect(), diagram.get_global_rect(), overlay.button_pressed]))
	var points: int = current_scene._ground.size() + current_scene._walls.size() + current_scene._roofs.size()
	if points < 900 or points > Policy.LIMIT:
		return _fail("Prepared scene point budget is wrong.")
	for group in [current_scene._ground, current_scene._walls, current_scene._roofs]:
		for at: Vector2 in group:
			if not Rect2(Vector2(2, 2), diagram.size - Vector2(4, 4)).has_point(at):
				return _fail("A scene point would be clipped by the diagram edge.")
	if current_scene._point_ink != null:
		return _fail("Ordinary preview should not build dense point commands.")
	var ordinary := await _capture(diagram, "ordinary")
	_tap(KEY_TAB)
	await process_frame
	_tap(KEY_ENTER)
	await process_frame
	if not status.text.contains("hidden, not deleted") or not overlay.button_pressed:
		return _fail("Point preview modified the overlay setting.")
	var ink: Node2D = current_scene._point_ink
	if not is_instance_valid(ink) or ink.get_parent() != diagram or not is_equal_approx(ink.modulate.a, 1.0):
		return _fail("The first point view must create one visible retained layer.")
	var scene := await _capture(diagram, "points")
	for i in 3:
		_tap(KEY_TAB)
		await process_frame
	_tap(KEY_ENTER)
	await process_frame
	if not status.text.contains("separate, fictional survey overlay") or not overlay.button_pressed:
		return _fail("Point preview did not restore the ordinary scene and overlay.")
	var restored := await _capture(diagram, "restored")
	if not ordinary.is_empty() and (ordinary == scene or ordinary != restored):
		return _fail("Preview pixels did not switch or fully restore.")
	if current_scene._point_ink != ink or not is_zero_approx(ink.modulate.a):
		return _fail("Ordinary view should retain but not paint the dense layer.")
	var point_button: Button = current_scene.get_node("Center/Content/Controls/Points")
	point_button.grab_focus()
	_tap(KEY_ENTER)
	await process_frame
	if current_scene._point_ink != ink or not is_equal_approx(ink.modulate.a, 1.0):
		return _fail("Repeating point view should reuse the initially retained layer.")
	var repeated := await _capture(diagram, "repeated-points")
	if not scene.is_empty() and scene != repeated:
		return _fail("Retained point layer changed the exact diagram pixels.")
	print("GSA_OTA_HIST11_POINT_DRAW_CACHE_PASS")
	# Exercise scoped ownership only after all optional native captures.
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = 7919
	idle._enable_if_available()
	if not OS.low_processor_usage_mode or OS.low_processor_usage_mode_sleep_usec != Idle.SLEEP_USEC:
		return _fail("The prepared drawing did not opt into idle rendering.")
	_tap(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != BRIEFING:
		return _fail("Preview did not return to the briefing.")
	if OS.low_processor_usage_mode or OS.low_processor_usage_mode_sleep_usec != 7919:
		return _fail("Closing the prepared drawing did not restore the frame loop.")
	OS.low_processor_usage_mode = saved_mode
	OS.low_processor_usage_mode_sleep_usec = saved_sleep
	print("GSA_OTA_HIST11_POINT_VIEW_IDLE_LIFECYCLE_PASS")
	print("GSA_OTA_HIST11_POINT_VIEW_PRACTICE_PASS")
	quit()


func _tap(key: Key) -> void:
	_key(key, true)
	_key(key, false)


func _vec(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


func _capture(diagram: Control, name: String) -> PackedByteArray:
	var output := OS.get_environment("GSA_POINT_VIEW_CAPTURE")
	if DisplayServer.get_name() == "headless" or output.is_empty():
		return PackedByteArray()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var region := image.get_region(Rect2i(diagram.get_global_rect()))
	if image.save_png(output.path_join(name + ".png")) != OK:
		push_error("Failed to save point view evidence")
		quit(1)
	return region.get_data()
