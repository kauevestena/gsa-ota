extends SceneTree
const Grid := preload("res://science/viaduct_underside_grid.gd")
const TEST_DATA := "res://tests/fixtures/hist_07_viaduct_grid_"
# Bit-identical inputs and results from gsa-spec #70 (6c7238ee232d832b0d4fb6d1f5cc72b21e7386ec).
const REWORK_DATA := "res://tests/fixtures/hist_07_viaduct_recollection_"


func _initialize() -> void:
	var inputs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_DATA + "inputs.json"))
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_DATA + "expected.json"))
	if inputs.suite != "hist-07-underside-grid/0.1.0" or expected.suite != inputs.suite or \
			Grid.AREA != expected.area_m2 or Grid.ROWS * Grid.COLUMNS != expected.total_cells:
		_fail("incorrect grid fixture profile")
		return
	for i in inputs.edge_samples_enu_m.size():
		var edge: Variant = expected.edge_cells[i]
		var grid_cell := Grid.OUTSIDE if edge == null else Vector2i(int(edge[0]), int(edge[1]))
		if Grid.cell_at(inputs.edge_samples_enu_m[i]) != grid_cell:
			_fail("wrong grid membership for edge %d" % i)
			return
	for case: Dictionary in inputs.cases:
		var counts := PackedInt32Array()
		counts.resize(100)
		for index in int(case.first_n_cells_at_20):
			counts[index] = 20
		counts[0] += int(case.extra_in_first_cell)
		for row: Array in case.get("overrides", []):
			counts[int(row[1]) * Grid.COLUMNS + int(row[0])] = int(row[2])
		var report := Grid.review_counts(counts)
		var answer: Dictionary = expected.cases[case.id]
		for field in ["count","covered","mean_density","coverage_passed","density_passed"]:
			if report[field] != answer[field]:
				_fail("wrong %s for %s" % [field, case.id])
				return
		if report.gaps.size() != 100 - int(answer.covered) or \
				report.gaps[0] != Vector2i(int(answer.first_gap[0]), int(answer.first_gap[1])) or \
				report.gaps[-1] != Vector2i(int(answer.last_gap[0]), int(answer.last_gap[1])):
			_fail("wrong gaps for " + case.id)
			return
	var positions := [[500630.0, 7401198.0, 105.2], [500730.0, 7401202.0, 106.0],
		[500729.999, 7401199.999, 105.6], [500730.001, 7401202.0, 105.6]]
	var prepared := Grid.review_prepared(positions)
	if prepared.count != 3 or prepared.covered != 0 or prepared.gaps.size() != 100 or \
			not Grid.review_prepared([[INF, 7401198.0, 105.2]]).is_empty():
		_fail("prepared rows counted outside the window or accepted malformed data")
		return
	if not _check_recollection():
		_fail("shared recollection spans did not match")
		return
	print("GSA_OTA_VIADUCT_RECOLLECTION_PASS 5 shared prepared comparisons, no delivery")
	print("GSA_OTA_VIADUCT_UNDERSIDE_GRID_PASS 4 prepared cases, 8 edge checks, no delivery")
	quit()


func _check_recollection() -> bool:
	var inputs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REWORK_DATA + "inputs.json"))
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REWORK_DATA + "expected.json"))
	if inputs.suite != "hist-07-viaduct-recollection/0.1.0" or expected.suite != inputs.suite:
		return false
	for case: Dictionary in inputs.cases:
		var counts := PackedInt32Array()
		counts.resize(Grid.ROWS * Grid.COLUMNS)
		counts.fill(Grid.MIN_PER_CELL)
		for cell: Array in case.sparse_cell_indices:
			counts[int(cell[1]) * Grid.COLUMNS + int(cell[0])] = 0
		var covered := counts.size() - int(case.sparse_cell_indices.size())
		var extra := int(case.eligible_distinct_returns) - covered * Grid.MIN_PER_CELL
		var first := counts.find(Grid.MIN_PER_CELL)
		if first < 0 or extra < 0:
			return false
		counts[first] += extra
		var checked := Grid.review_counts(counts)
		# Panel outcomes are prepared independent inputs; form status is
		# deliberately not part of the cloud outcome used for the advice.
		var cloud_passed: bool = checked.coverage_passed and checked.density_passed and case.panel_checks_passed
		var spans := Grid.recollection_sections(checked.gaps, cloud_passed)
		var want: Dictionary = expected.cases[case.id]
		if checked.covered != want.covered_cells or checked.mean_density != want.mean_density or \
				cloud_passed != want.cloud_passed or spans.size() != want.sections_m.size():
			return false
		for i in spans.size():
			if spans[i] != Vector2i(int(want.sections_m[i][0]), int(want.sections_m[i][1])):
				return false
	return true


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
