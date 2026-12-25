extends "res://tests/hist08_original_office_panels_smoke.gd"
const Comparison := preload("res://science/hist08_cumulative_office.gd")
const ROOT := "res://tests/fixtures/hist08_cumulative_office/"
const PANEL_SCENE := "res://campaign/hist_08_original_panels_practice.tscn"
const EXERCISE := "res://campaign/hist_08_cumulative_practice.tscn"


func _run() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "inputs.json"))
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "expected.json"))
	if spec.suite != "hist-08-original-cumulative-office/0.1.0" or reference.suite != spec.suite \
			or spec.source_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or spec.cases.size() != 5:
		return _fail("Wrong cumulative Office fixture.")
	var evidence := {}
	for name: String in spec.cases:
		var case: Dictionary = spec.cases[name]
		var rows := Comparison.prepared(case.protected)
		var before := var_to_bytes(rows)
		var actual := Comparison.review(rows, case.protected.size(), case.filter)
		if actual.is_empty() or not _same(actual.witness, reference.reports[name]) or var_to_bytes(rows) != before:
			return _fail("Original cumulative report differs in %s: %s." % [name, actual.get("witness")])
		evidence[name] = actual
	var off: Dictionary = evidence.full_filter_off
	var on: Dictionary = evidence.full_same_batches_filter_on
	if evidence.west_offloaded != evidence.middle_still_pending or off.derived_ids != on.derived_ids \
			or off.retained_ids[3005] != 3006 or on.retained_ids[3005] != 3007:
		return _fail("Pending data changed the report, or recipe renumbered evidence.")
	if not _review_duplicate_boundary():
		return _fail("Combined review collapsed a relative-panel ID or lost the first absolute sample.")
	print("GSA_OTA_HIST08_CUMULATIVE_SHARED_SAMPLES_PASS")
	if not _check_cropped_handoff():
		return _fail("The cropped Office handoff changed accepted or rejected evidence.")
	print("GSA_OTA_HIST08_CROPPED_HANDOFF_PASS")
	if not _check_index_handoff():
		return _fail("Validated indices changed return identity or filtering order.")
	print("GSA_OTA_HIST08_VALIDATED_FILTER_INDEX_PASS")
	if not _check_panel_candidate_handoff():
		return _fail("The bounded panel candidate handoff changed original check metrics or density.")
	print("GSA_OTA_HIST08_PANEL_CANDIDATE_EXACT_PASS 9")
	print("GSA_OTA_HIST08_CUMULATIVE_OFFICE_PASS 5")
	change_scene_to_file(PANEL_SCENE)
	await scene_changed
	_press(KEY_TAB)
	await process_frame
	var link := root.gui_get_focus_owner()
	if link == null or link.name != "RainCumulative":
		return _fail("Cumulative comparison is not keyboard-reachable from the panel checks.")
	_press(KEY_ENTER)
	await scene_changed
	if current_scene.scene_file_path != EXERCISE:
		return _fail("The panel exercise did not open the cumulative comparison.")
	var choices: OptionButton = current_scene.get_node("Center/Content/Choices")
	var result: Label = current_scene.get_node("Center/Content/Result")
	if root.gui_get_focus_owner() != choices or result.text != "No protected evidence. No Office report.":
		return _fail("The opening pending view is missing.")
	var partial := ""
	for case in [1, 2, 3, 4]:
		_press(KEY_ENTER)
		await process_frame
		_press(KEY_DOWN)
		await process_frame
		_press(KEY_ENTER)
		await process_frame
		if choices.selected != case:
			return _fail("The keyboard did not select the expected comparison.")
		match case:
			1:
				partial = result.text
				if not partial.contains("150 / 300"):
					return _fail("The west upload did not cover half the pavement.")
			2:
				if result.text != partial:
					return _fail("Pending middle evidence appeared in the Office.")
			3:
				if not result.text.contains("Geometry: PASS") or not result.text.contains("NOT ELIGIBLE"):
					return _fail("Unfiltered quality incorrectly bypassed the recipe.")
			4:
				if not result.text.contains("Recipe removed: 1") or not result.text.contains("Report: ELIGIBLE"):
					return _fail("The filtered report's removal or eligibility is missing.")
	var shot := OS.get_environment("GSA_CUMULATIVE_OFFICE_SCREENSHOT")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(shot) != OK:
			return _fail("Could not save the cumulative Office screen.")
	_press(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != PANEL_SCENE:
		return _fail("The cumulative comparison did not return to the panel checks.")
	print("GSA_OTA_HIST08_CUMULATIVE_OFFICE_PRACTICE_PASS")
	quit(0)



func _check_cropped_handoff() -> bool:
	var seeded := Comparison.prepared(["west"])
	var row: Dictionary = seeded[0]
	var bad_outside := row.duplicate(true)
	# A dim return far outside Office still belongs to raw validation.
	# Neither applying the filter nor excluding it can hide a bad row.
	bad_outside.position_enu_m = [0, 0, 0]
	bad_outside.intensity = 0.0
	var bad_id := bad_outside.duplicate(true)
	bad_id.id = 0.5
	var bad_time := bad_outside.duplicate(true)
	bad_time.time_s = INF
	var bad_ordinal := bad_outside.duplicate(true)
	bad_ordinal.number = 4
	var bad_position := bad_outside.duplicate(true)
	bad_position.position_enu_m = [0, NAN, 0]
	var bad_intensity := bad_outside.duplicate(true)
	bad_intensity.intensity = -0.01
	for malformed: Variant in [null, bad_id, bad_time, bad_ordinal, bad_position, bad_intensity]:
		for filtered: bool in [false, true]:
			var raw := [row, malformed]
			var before := var_to_bytes(raw)
			if not Comparison.review(raw, 1, filtered).is_empty() or var_to_bytes(raw) != before:
				return false
	# The public density-only reader still validates untrusted documents.
	if not Comparison.Density.review([row, bad_time]).is_empty():
		return false
	if not Comparison.Density._review_with_samples([row, bad_id]).is_empty():
		return false
	# Include repeated observations and rows already physically inside.
	var duplicate: Array = [row, row.duplicate(true), seeded[1], seeded[17], seeded[2]]
	var strict := Comparison.Density._review_with_samples(duplicate)
	var composed := Comparison.Density._review_cropped_validated(duplicate)
	return not strict.is_empty() and var_to_bytes(strict) == var_to_bytes(composed)

func _check_index_handoff() -> bool:
	var full := Comparison.prepared(["west", "middle", "east"])
	var sample := full.slice(0, 22).duplicate(true)
	# Scientific IDs can repeat, but each supported scratch row stays
	# distinct. Keep a dim neighbor in support without retaining it.
	sample[3].intensity = 0.239
	sample[5].intensity = 0.24
	sample[9].id = sample[5].id
	sample.push_front(sample[5].duplicate(true))
	sample.push_back({"id": sample[5].id, "number": 1, "time_s": 12., "intensity": 1.,
		"position_enu_m": [0., 0., 0.]})
	for raw: Array in [[], full, sample]:
		var input: Array = []
		for index in raw.size():
			input.append({"id": str(index), "intensity": raw[index].intensity,
				"position_enu_m": raw[index].position_enu_m})
		var before := var_to_bytes(raw)
		for filtered: bool in [false, true]:
			var synthetic := Comparison.Filter.review_original(input, filtered)
			var checked := Comparison.Filter._review_validated_original(raw, filtered)
			var report := Comparison.review(raw, 1, filtered)
			if checked.removed_by_recipe != synthetic.removed_by_recipe or var_to_bytes(raw) != before:
				return false
			for pair in [["retained_ids", "retained_indices"], ["derived_ids", "derived_indices"]]:
				var indices: Array[int] = []
				var ids: Array = []
				for key: String in synthetic[pair[0]]:
					indices.append(int(key))
					ids.append(int(raw[int(key)].id))
				if var_to_bytes(checked[pair[1]]) != var_to_bytes(indices) or report[pair[0]] != ids:
					return false
	return true


func _review_duplicate_boundary() -> bool:
	var sample_rows := Panels.prepared_example([
		[0., 0., 0., 0., 0.], [0.07, 0.07, 0.07, 0.07, 0.07], [-0.07, -0.07, -0.07, -0.07, -0.07]])
	var first: Dictionary = sample_rows[0]
	var p: Array = first.position_enu_m
	var edge := float(Avenue.CHECKS[0][0]) - 0.80
	sample_rows.push_front({"id": first.id, "time_s": first.time_s + 0.03, "number": 1,
		"position_enu_m": [edge - 0.000001, p[1], p[2]]})
	# Same scientific key across the edge; a different return ordinal
	# keeps the later inside sample distinct. Absolute and relative rules
	# must not accidentally use the same deduplication.
	for witness in [[161, 1, -0.000001], [162, 1, 0.000001], [163, 2, 0.000001]]:
		sample_rows.append({"id": witness[0], "time_s": 4.0, "number": witness[1],
			"position_enu_m": [edge + witness[2], p[1], p[2]]})
	var originals := []
	for run in 2:
		if run != 0:
			sample_rows.reverse()
		var immutable := var_to_bytes(sample_rows)
		var prepared := Comparison.Density._review_with_samples(sample_rows)
		var review := Panels._compare(prepared.in_office, prepared.cloud_unique)
		originals.append(review.plane_counts[0])
		if var_to_bytes(prepared.density) != var_to_bytes(Comparison.Density.review(sample_rows)) or \
				var_to_bytes(review) != var_to_bytes(Panels.review(sample_rows)) or var_to_bytes(sample_rows) != immutable:
			return false
	# Reversing the two first-seen identities must actually exercise the edge.
	return originals == [5, 7]

# The general reader must continue to collect every cropped row. The new
# cumulative-only path retains at most possible easting candidates and
# reports the full original count separately. Check both identity rules,
# ordered sums, inclusive boundary, and first-ID-wins outside the panels.
func _check_panel_candidate_handoff() -> bool:
	var original := Comparison.prepared(["west","middle","east"])
	var concentrated := original.slice(0, 240).duplicate(true)
	for i in concentrated.size():
		var ref: Array = Comparison.Avenue.CHECKS[i % 3]
		concentrated[i].position_enu_m = [ref[0], ref[1], ref[2]]
	if not Comparison.Density._prefer_panel_candidates(original) \
			or Comparison.Density._prefer_panel_candidates(concentrated) \
			or Comparison.Density._prefer_panel_candidates(original.slice(0, 30)):
		return false
	var concentrated_full := Comparison.Density._review_cropped_validated(concentrated)
	var concentrated_subset := Comparison.Density._review_cropped_panel_candidates_validated(concentrated)
	if var_to_bytes(concentrated_full.density) != var_to_bytes(concentrated_subset.density) or \
			var_to_bytes(Comparison.Panels._compare(concentrated_full.in_office, concentrated_full.cloud_unique)) != \
			var_to_bytes(Comparison.Panels._compare(concentrated_subset.in_office, concentrated_subset.cloud_unique, concentrated_subset.density.in_support)):
		return false
	print("GSA_OTA_HIST08_PANEL_ADAPTIVE_PASS 3")
	var cases: Array = [[], Comparison.prepared(["west"]), original]
	var reverse := original.duplicate(); reverse.reverse(); cases.append(reverse)
	var refs: Array = Comparison.Avenue.CHECKS
	var boundary: Array = []
	var seq := 10_000
	for ref: Array in refs:
		for offset: float in [-0.800001, -0.8, -0.799999, 0.0, 0.799999, 0.8, 0.800001]:
			for delta: float in [-0.8, 0.0, 0.8, 0.800001]:
				seq += 1
				boundary.append({"id":seq,"time_s":seq * .001,"number":1,"intensity":.7,
					"position_enu_m":[ref[0]+offset,ref[1]+delta,ref[2]]})
	cases.append(boundary)
	var repeated := boundary.duplicate(true)
	var first: Dictionary = repeated[0].duplicate(true)
	first.position_enu_m = [Comparison.Avenue.WEST, Comparison.Avenue.NORTH, Comparison.Avenue.ROAD_UP]
	repeated.push_front(first) # excluded candidate still owns cloud ID
	var same_measure: Dictionary = repeated[9].duplicate(true)
	same_measure.id = 70_000
	repeated.push_back(same_measure) # relative distinct, absolute same
	cases.append(repeated)
	var rep_reverse := repeated.duplicate(); rep_reverse.reverse(); cases.append(rep_reverse)
	cases.append(original.slice(0, 122))
	var empty_candidates := original.filter(func(row): return row.position_enu_m[0] < Comparison.Avenue.CHECKS[0][0] - 1.0)
	cases.append(empty_candidates)
	for raw: Array in cases:
		# The cropped validated path is private and gets only true Office rows.
		var cropped := raw.filter(func(row):return Comparison.Avenue.office_contains(row.position_enu_m))
		var before := var_to_bytes(cropped)
		var all := Comparison.Density._review_cropped_validated(cropped)
		var subset := Comparison.Density._review_cropped_panel_candidates_validated(cropped)
		if var_to_bytes(all.density) != var_to_bytes(subset.density) or var_to_bytes(cropped)!=before:
			return false
		var full := Comparison.Panels._compare(all.in_office,all.cloud_unique)
		var reduced := Comparison.Panels._compare(subset.in_office,subset.cloud_unique,subset.density.in_support)
		if var_to_bytes(full)!=var_to_bytes(reduced) or subset.in_office.size()>all.in_office.size():
			return false
		if raw.size()>5000 and subset.in_office.size()>250:
			return false
	return true
