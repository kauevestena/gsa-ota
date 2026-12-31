extends RefCounted
## Report-level gates for the original Lost Storm Drains survey.
## Receives distinct image evidence and independent ENU check residuals.
## No capture, clock, inventory mutation, live weather, or reward code.

const TARGETS := 12
const MIN_RESOLVED := 11 # ceil(0.90 * 12)
const MIN_CHECKS := 3
const MAX_RMSE_M := 2.0


static func review(evidence: Dictionary) -> Dictionary:
	var resolved: Variant = evidence.get("resolved_ids")
	var images: Variant = evidence.get("usable_images")
	var checks: Variant = evidence.get("check_residuals_enu_m")
	if not resolved is Array or not images is Array or not checks is Array \
			or not evidence.get("privacy_redacted") is bool or not evidence.get("format_valid") is bool:
		return _invalid()
	var required := {}
	for i in range(1, TARGETS + 1):
		required["manhole_%02d" % i] = 0
	for id in resolved:
		if not id is String:
			return _invalid()
		if required.has(id):
			required[id] = 1
	var count := 0
	for present: int in required.values():
		count += present
	var usable := 0
	for flag in images:
		if not flag is bool:
			return _invalid()
		if flag:
			usable += 1
	var sum_squared := 0.0
	for vector in checks:
		if not vector is Array or vector.size() != 3:
			return _invalid()
		for coordinate in vector:
			if not (coordinate is float or coordinate is int) or not is_finite(float(coordinate)):
				return _invalid()
			var metres := float(coordinate)
			sum_squared += metres * metres
		if not is_finite(sum_squared):
			return _invalid()
	var rmse: Variant = null if checks.size() < MIN_CHECKS else sqrt(sum_squared / float(checks.size()))
	var failures: Array[String] = []
	if count < MIN_RESOLVED:
		failures.append("feature_completeness")
	if images.is_empty() or usable * 5 < images.size() * 4:
		failures.append("valid_image_fraction")
	if rmse == null:
		failures.append("insufficient_checkpoints")
	elif rmse > MAX_RMSE_M + 1e-12:
		failures.append("absolute_rmse")
	if not evidence.privacy_redacted:
		failures.append("privacy_redacted")
	if not evidence.format_valid:
		failures.append("format_valid")
	return {
		"approved": failures.is_empty(), "failures": failures, "resolved_count": count,
		"image_count": images.size(), "usable_count": usable, "check_count": checks.size(),
		"absolute_rmse_m": rmse
	}


static func _invalid() -> Dictionary:
	return {"approved": false, "failures": ["invalid_evidence"]}
