extends SceneTree

const Planes := preload("res://science/hist_11_cloud_planes.gd")
const EPS := 5.0e-10


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		_fail("Pass the pinned plane and geometry fixture directories.")
		return
	var src = _load(args[0], "inputs.json")
	var want = _load(args[0], "expected.json")
	var geometry = _load(args[1], "expected.json")
	var authored = _load(args[1], "inputs.json")
	if not src is Dictionary or not want is Dictionary or not geometry is Dictionary \
			or src.suite != "hist-11-sector-cloud-planes/0.1.0" or want.suite != src.suite \
			or not authored is Dictionary or authored.sectors.size() != 4 \
			or src.cases.size() != 4 or want.results.size() != 4 or geometry.sectors.size() != 4:
		_fail("Missing shared plane or geometry evidence.")
		return
	for sector: Dictionary in authored.sectors:
		var id: String = sector.id
		var refs := Planes.patches(id)
		if refs.size() != 2:
			_fail("Missing authored checks: " + id)
			return
		for i in refs.size():
			var center: PackedFloat64Array = refs[i].center_enu_m
			var normal: PackedFloat64Array = refs[i].normal_enu
			var normalization := sqrt(1 + sector.grade * sector.grade + sector.crossfall * sector.crossfall)
			if refs[i].id != want.checkpoint_ids[id][i] or refs[i].chainage_m != authored.chainages_m[i] \
					or center[0] != sector.start_east_m + authored.chainages_m[i] or center[1] != sector.north_m \
					or absf(center[2] - geometry.sectors[id].check_up_m[i]) > EPS \
					or absf(normal[0] + sector.grade / normalization) > EPS \
					or absf(normal[1] + sector.crossfall / normalization) > EPS \
					or absf(normal[2] - 1.0 / normalization) > EPS:
				_fail("Wrong authored checkpoint: " + id)
				return
	for i in src.cases.size():
		var witness: Dictionary = src.cases[i]
		var expected: Dictionary = want.results[i]
		var refs := Planes.patches(witness.sector)
		var points := []
		for row: Array in witness.points:
			var center: PackedFloat64Array = refs[0 if row[0] == 16 else 1].center_enu_m
			points.append([center[0] + row[1], center[1] + row[2], center[2] + row[3]])
		var before := JSON.stringify(points)
		var report := Planes.review(witness.sector, points)
		if report.get("passes") != expected.passes or report.get("recollect") != expected.recollect \
				or JSON.stringify(points) != before or witness.id != expected.id or report.patches.size() != 2:
			_fail("Wrong plane verdict: " + witness.id)
			return
		for j in report.patches.size():
			var patch: Dictionary = report.patches[j]
			var rmse: Variant = expected.rmse_m[j]
			if patch.id != refs[j].id or patch.sample_count != expected.samples[j] \
					or patch.allowed_rmse_m != .050 or patch.passed != not expected.recollect.has(patch.id) \
					or absf(patch.max_abs_m - expected.max_abs_m[j]) > EPS \
					or (rmse == null and patch.rmse_m != null) \
					or (rmse != null and (patch.rmse_m == null or absf(patch.rmse_m - rmse) > EPS)):
				_fail("Wrong independent residual: " + witness.id + " " + patch.id)
				return
	if not Planes.review("unknown", []).is_empty() \
			or not Planes.review("final_sector_old_center", [[0, INF, 0]]).is_empty():
		_fail("Invalid evidence must not pass.")
		return
	print("GSA_OTA_HIST11_CLOUD_PLANES_PASS 4 original-rule shared fixtures")
	quit()


func _load(directory: String, filename: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(filename)))


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
