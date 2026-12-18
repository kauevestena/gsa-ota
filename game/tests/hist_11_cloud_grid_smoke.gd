extends SceneTree

const Grid := preload("res://science/hist_11_cloud_grid.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Pass the pinned shared grid fixture directory.")
		return
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("inputs.json")))
	if not source is Dictionary or source.get("cases", []).size() != 4 or source.get("edge_samples_enu_m", []).size() != 8:
		_fail("Missing shared grid cases.")
		return
	var axes := Grid.grid(source.footprint_enu_m, source.cell_m)
	var edge_cells := []
	for point: Array in source.edge_samples_enu_m:
		var cell := Grid.cell_at(axes, point)
		edge_cells.append(null if cell.x < 0 else [cell.x, cell.y])
	var decisions := {}
	for witness: Dictionary in source.cases:
		var counts := {}
		for y in axes[1].size() - 1:
			for x in axes[0].size() - 1:
				counts[Vector2i(x, y)] = int(witness.default_counts_south_north[y])
		for sample: Array in witness.count_overrides_east_north_count:
			counts[Vector2i(int(sample[0]), int(sample[1]))] = int(sample[2])
		var result := Grid.summarize(axes, counts, source.min_density_per_m2, source.min_coverage)
		if result.is_empty() or result.useful_area != 160.0 or result.total != 64:
			_fail("Clipped footprint cells had the wrong area.")
			return
		var sparse := PackedStringArray()
		for cell: Vector2i in result.sparse_cells:
			sparse.append("%d_%d" % [cell.x, cell.y])
		decisions[witness.id] = [result.points, result.covered, result.mean_density,
			result.coverage_pass, result.density_pass, Array(sparse)]
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("expected.json")))
	if not expected is Dictionary or expected.area_m2 != 160.0 or expected.total_cells != 64 \
			or expected.edge_sample_cells.size() != edge_cells.size() or expected.cases.size() != decisions.size():
		_fail("Missing shared grid expectations.")
		return
	for i in edge_cells.size():
		var a: Variant = edge_cells[i]
		var b: Variant = expected.edge_sample_cells[i]
		if (a == null) != (b == null) or (a != null and (a[0] != b[0] or a[1] != b[1])):
			_fail("Mismatched shared grid boundary: %d" % i)
			return
	for id: String in decisions:
		var a: Array = decisions[id]
		var b: Array = expected.cases.get(id, [])
		if b.size() != 6 or a[0] != b[0] or a[1] != b[1] or absf(a[2] - b[2]) > 1.0e-12 \
				or a[3] != b[3] or a[4] != b[4] or a[5] != b[5]:
			_fail("Mismatched shared coverage/density decision: " + id)
			return
	print("GSA_OTA_HIST11_CLOUD_GRID_PASS 8 boundaries, 4 coverage and density cases")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
