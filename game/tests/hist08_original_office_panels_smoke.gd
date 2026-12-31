extends SceneTree
const Panels := preload("res://science/hist08_rain_office_panels.gd")
const Avenue := preload("res://campaign/hist_08_reference_map.gd")
const DIR := "res://tests/fixtures/hist08_office_panels/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "inputs.json"))
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "expected.json"))
	if spec.suite != "hist-08-original-office-panels/0.1.0" or expected.suite != spec.suite 			or spec.source_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" 			or not _same(spec.reference_enu_m, Avenue.CHECKS):
		return _fail("Wrong original check-panel reference.")
	for case: Dictionary in spec.cases:
		var rows := Panels.prepared_example(case.residuals_by_panel_m, case.get("additional_enu_m", []))
		var before := var_to_bytes(rows)
		var report := Panels.review(rows)
		if report.is_empty() or var_to_bytes(rows) != before:
			return _fail("Panel review could not read the prepared evidence without editing it.")
		for key in expected.cases[case.id]:
			if not report.has(key) or not _same(report[key], expected.cases[case.id][key]):
				return _fail("Panel check %s differs on %s." % [key, case.id])
	print("GSA_OTA_HIST08_ORIGINAL_OFFICE_PANELS_PASS ", spec.cases.size())
	if not _window_equivalence():
		return _fail("Panel bounds changed exact membership, rounding or evidence order.")
	print("GSA_OTA_HIST08_PANEL_WINDOW_EXACT_PASS")
	var density := "res://campaign/hist_08_original_density_practice.tscn"
	change_scene_to_file(density)
	await scene_changed
	_press(KEY_TAB)
	await process_frame
	var link := root.gui_get_focus_owner()
	if link == null or link.name != "RainPanels":
		return _fail("Keyboard cannot reach check-panel practice from coverage and density.")
	_press(KEY_ENTER)
	await scene_changed
	var choices: OptionButton = current_scene.get_node("Center/Content/Choices")
	var result: Label = current_scene.get_node("Center/Content/Result")
	if root.gui_get_focus_owner() != choices or not result.text.contains("0.25 m · FAIL") \
			or not result.text.contains("0.00 m · PASS"):
		return _fail("The common-bias comparison is missing.")
	for case in [1, 2]:
		_press(KEY_ENTER)
		await process_frame
		_press(KEY_DOWN)
		await process_frame
		_press(KEY_ENTER)
		await process_frame
		var expected_text := "0.14 m · FAIL" if case == 1 else "Insufficient data"
		if choices.selected != case or not result.text.contains(expected_text) or not result.text.contains("· PASS"):
			return _fail("Unexpected keyboard comparison for choice %d." % case)
	var screenshot := OS.get_environment("GSA_RAIN_PANELS_SCREENSHOT")
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(screenshot) != OK:
			return _fail("Could not record the practice result.")
	_press(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != density:
		return _fail("Check-panel practice did not return to density.")
	print("GSA_OTA_HIST08_ORIGINAL_OFFICE_PANELS_PRACTICE_PASS")
	quit(0)

func _window_equivalence() -> bool:
	var all_rows: Array[Dictionary] = []
	var unique_rows: Array[Dictionary] = []
	for ref: Array in Avenue.CHECKS:
		var id_base := all_rows.size() + 1
		var id := id_base
		for axis in 2:
			for sign_value: float in [-1.0, 1.0]:
				for offset: float in [-0.000001, 0.0, 0.000001]:
					var p := ref.duplicate()
					p[axis] += sign_value * (Panels.WINDOW + offset)
					p[2] += (id - id_base) * 0.013
					var row := {"id": id, "position_enu_m": p}
					all_rows.append(row)
					# Deliberately omit one measurement from cloud-wide
					# uniqueness even though it remains a relative witness.
					if id != id_base + 1:
						unique_rows.append(row)
					id += 1
		all_rows.append({"id": id_base + 1, "position_enu_m": [ref[0], ref[1], ref[2] - 0.17]})
		all_rows.append({"id": id_base + 2, "position_enu_m": [ref[0], ref[1], ref[2] + 0.18]})
	for reversed in [false, true]:
		if reversed:
			all_rows.reverse()
			unique_rows.reverse()
		var actual := Panels._compare(all_rows, unique_rows)
		var expected := _legacy_compare(all_rows, unique_rows)
		if var_to_bytes(actual) != var_to_bytes(expected) or actual.plane_counts != [7, 7, 7]:
			return false
	return true


func _legacy_compare(in_office: Array[Dictionary], cloud_unique: Array[Dictionary]) -> Dictionary:
	var plane_counts: Array[int] = []
	var estimates: Array = []
	var worst := 0.0
	var missing_plane := false
	for ref: Array in Avenue.CHECKS:
		var count := 0
		var square_sum := 0.0
		for row in cloud_unique:
			if _in_panel(row.position_enu_m, ref):
				var error: float = row.position_enu_m[2] - ref[2]
				square_sum += error * error
				count += 1
		plane_counts.append(count)
		if count > 0:
			worst = maxf(worst, sqrt(square_sum / count))
		else:
			missing_plane = true
		# The original relative estimates count distinct IDs per panel,
		# not the cloud-wide rounded measurement identity used by planes.
		var panel_ids := {}
		var height_sum := 0.0
		for row in in_office:
			var id := int(row.id)
			if _in_panel(row.position_enu_m, ref) and not panel_ids.has(id):
				panel_ids[id] = true
				height_sum += float(row.position_enu_m[2])
		estimates.append(height_sum / panel_ids.size() if panel_ids.size() >= Panels.RELATIVE_MIN else null)
	var pairs := 0
	var pair_squares := 0.0
	for i in range(Avenue.CHECKS.size() - 1):
		if estimates[i] == null or estimates[i + 1] == null:
			break
		var expected: float = Avenue.CHECKS[i + 1][2] - Avenue.CHECKS[i][2]
		var difference: float = estimates[i + 1] - estimates[i] - expected
		pair_squares += difference * difference
		pairs += 1
	var relative: Variant = sqrt(pair_squares / pairs) if pairs == 2 else null
	return {"in_office": in_office.size(), "plane_counts": plane_counts,
		"absolute_status": "passed" if not missing_plane and worst <= Panels.ABSOLUTE_MAX + 1e-12 else "failed",
		"worst_plane_rmse_m": worst if not missing_plane else null,
		"relative_status": "insufficient_data" if relative == null else (
			"passed" if relative <= Panels.RELATIVE_MAX + 1e-12 else "failed"),
		"relative_rmse_m": relative, "relative_pair_count": pairs}


func _in_panel(p: Array, ref: Array) -> bool:
	return p[0] >= ref[0] - Panels.WINDOW and p[0] <= ref[0] + Panels.WINDOW 		and p[1] >= ref[1] - Panels.WINDOW and p[1] <= ref[1] + Panels.WINDOW


func _press(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _same(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return absf(a - b) <= 1e-9
	return a == b


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
