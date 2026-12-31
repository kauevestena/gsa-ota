extends SceneTree

const QC = preload("res://science/drainage_delivery_qc.gd")
# Source is the unchanged shared cases.json at 008e5640820e55d52a3666a536a43c981f670c19.
const WITNESS := "res://tests/fixtures/hist_02_delivery_quality.json"


func _initialize() -> void:
	var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string(WITNESS))
	if not fixture is Dictionary or fixture.get("contract") != "hist-02-delivery-qc" \
			or not fixture.get("base_input") is Dictionary or not fixture.get("cases") is Array \
			or fixture.cases.size() != 10:
		_fail("Expected all ten original-drainage delivery witnesses.")
		return
	for case: Dictionary in fixture.cases:
		var evidence: Dictionary = fixture.base_input.duplicate(true)
		evidence.merge(case.input, true)
		var report := QC.review(evidence)
		if report.failures != case.expected_failures or report.approved != case.expected_failures.is_empty():
			_fail("Delivery gates disagree with shared case " + str(case.id))
			return
		if case.id == "all_inclusive_boundaries" and (report.resolved_count != 11 \
				or report.usable_count != 8 or report.image_count != 10 or report.check_count != 3 \
				or not is_equal_approx(report.absolute_rmse_m, 2.0)):
			_fail("The 11 of 12, 8 of 10 and 2 m boundaries must be visible in the result.")
			return
	for example: Array in [["resolved_ids", [false]], ["usable_images", [1]],
			["check_residuals_enu_m", [[0, 1, INF]]], ["check_residuals_enu_m", [[1e300, 0, 0]]],
			["check_residuals_enu_m", [[0, 1]]], ["check_residuals_enu_m", [[0, 0, "2"]]],
			["privacy_redacted", "true"], ["format_valid", 1]]:
		var invalid: Dictionary = fixture.base_input.duplicate(true)
		invalid[example[0]] = example[1]
		var report := QC.review(invalid)
		if report.approved or report.failures != ["invalid_evidence"]:
			_fail("Invalid report evidence was accepted: " + str(example[0]))
			return
	print("GSA_OTA_HIST02_DELIVERY_BOUNDARIES_PASS 10")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
