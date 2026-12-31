extends SceneTree

const Review := preload("res://science/viaduct_height_form.gd")
const INPUTS := "res://tests/fixtures/hist_07_viaduct_height_inputs.json"
const EXPECTED := "res://tests/fixtures/hist_07_viaduct_height_expected.json"


func _initialize() -> void:
	var inputs: Variant = JSON.parse_string(FileAccess.get_file_as_string(INPUTS))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXPECTED))
	if not inputs is Dictionary or not expected is Dictionary or inputs.get("suite") != "hist-07-height-form/0.1.0" \
			or inputs.cases.size() != 9 or expected.size() != 9:
		_fail("The pinned HIST-07 fixture pair must contain nine cases.")
		return
	for control: Dictionary in inputs.published_controls:
		if Review.PUBLISHED.get(control.id) != {"h_m":control.h_m, "n_g_m":control.n_g_m}:
			_fail("Published height cues drifted for: " + control.id)
			return
	for row: Dictionary in inputs.cases:
		var actual := Review.review(row.submissions)
		var truth: Dictionary = expected[row.id]
		var maximum: Variant = actual.max_field_error_m
		var target: Variant = truth.max_field_error_m
		if actual.height_gate_passed != truth.height_gate_passed or actual.reason_key != truth.reason_key \
				or actual.evaluated_controls != truth.evaluated_controls or ((maximum == null) != (target == null)) \
				or (maximum != null and absf(maximum - target) > 1e-12):
			_fail("Unexpected height result for %s: %s" % [row.id, actual])
			return
	var bad: Array = inputs.cases[0].submissions.duplicate(true)
	bad[0].reported_h_m = INF
	if Review.review(bad).reason_key != Review.INCOMPLETE:
		_fail("Non-finite fields must not pass the height review.")
		return
	print("GSA_OTA_HIST07_HEIGHT_FORM_FIXTURES_PASS 9 shared cases, published controls and non-finite guard")
	quit()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
