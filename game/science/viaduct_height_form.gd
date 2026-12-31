extends RefCounted
## The original HIST-07 vertical-reference form. No cloud, save, or campaign logic.
## Published V01–V03 values: gsa-spec 0492d3ef, hist-07-height-form/0.1.0.

const PUBLISHED := {
	"V01": {"h_m": 100.8, "n_g_m": 11.2235},
	"V02": {"h_m": 101.0, "n_g_m": 11.2815},
	"V03": {"h_m": 101.2, "n_g_m": 11.3395},
}
const TOLERANCE_M := 0.02
const VALID := "cq.viaduct_height_reference_valid"
const SWAPPED := "cq.error.vertical_reference_h_and_orthometric_H_swapped"
const OUTSIDE := "cq.error.vertical_reference_tolerance_exceeded"
const INCOMPLETE := "city.viaduct.incomplete_heights"


static func review(submissions: Array) -> Dictionary:
	if submissions.size() != PUBLISHED.size():
		return _result(INCOMPLETE, submissions.size())
	var seen := {}
	var maximum := 0.0
	var swapped := false
	for submission: Variant in submissions:
		if not submission is Dictionary:
			return _result(INCOMPLETE, submissions.size())
		var id: Variant = submission.get("id")
		var reported_h: Variant = submission.get("reported_h_m")
		var reported_upper_h: Variant = submission.get("reported_orthometric_m")
		if not PUBLISHED.has(id) or seen.has(id) or submission.get("bound_control") != id \
				or not _finite_height(reported_h) or not _finite_height(reported_upper_h):
			return _result(INCOMPLETE, submissions.size())
		seen[id] = true
		var control: Dictionary = PUBLISHED[id]
		var expected_h: float = control.h_m
		var n_g: float = control.n_g_m
		var expected_upper_h := expected_h - n_g
		maximum = maxf(maximum, maxf(absf(reported_h - expected_h), absf(reported_upper_h - expected_upper_h)))
		if n_g > 2.0 * TOLERANCE_M and absf(reported_h - expected_upper_h) <= TOLERANCE_M \
				and absf(reported_upper_h - expected_h) <= TOLERANCE_M:
			swapped = true
	var reason := SWAPPED if swapped else (VALID if maximum <= TOLERANCE_M else OUTSIDE)
	return _result(reason, submissions.size(), maximum)


static func _finite_height(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _result(reason: String, count: int, maximum: Variant = null) -> Dictionary:
	return {
		"height_gate_passed": reason == VALID,
		"reason_key": reason,
		"evaluated_controls": count,
		"max_field_error_m": maximum,
	}
