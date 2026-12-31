extends SceneTree

const Camera := preload("res://science/camera_kernel.gd")
const Inventory := preload("res://science/drainage_ray_inventory.gd")
const QC := preload("res://science/drainage_delivery_qc.gd")
# Pinned camera-initial 1280×720, horizontal FOV 90°, height 1.4 m from CaptureCityPhoto.
const K := {"width": 1280, "height": 720, "fx": 640.0, "fy": 640.0, "cx": 640.0, "cy": 360.0}
const BIAS := [0.30, -0.20, 0.10]


func _initialize() -> void:
	# Byte-identical shared layout and replay from d0db35a2b91fc431d26175edcb71665bcd8a9d49.
	const ROUTE := "res://tests/fixtures/hist-02-two-pass/passes.json"
	const LAYOUT := "res://tests/fixtures/hist-02-drainage-layout/layout.json"
	var route: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROUTE))
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	var first: Array = []
	var second: Array = []
	for item: Dictionary in layout.targets:
		first.append(_observe(item, route.visits[0].platform_offset_enu_m, "1"))
		second.append(_observe(item, route.visits[1].platform_offset_enu_m, "2"))
	var one_pass := Inventory.reconstruct(first + first)
	if one_pass.status != "ok" or not one_pass.points.is_empty():
		_fail("Single-view repeats invented a position")
		return
	var rejected := second.duplicate(true)
	for shutter: Dictionary in rejected:
		shutter.qualified = false
	if not Inventory.reconstruct(first + rejected).points.is_empty():
		_fail("Unusable photos were allowed to complete the survey")
		return
	var both := Inventory.reconstruct(first + second)
	if both.status != "ok" or both.points.size() != 12 or Inventory.reconstruct(second + first) != both:
		_fail("The qualified evidence did not resolve all targets in stable order")
		return
	var residuals: Array = []
	var check_sample := 0
	for item: Dictionary in layout.targets:
		var fit: Dictionary = both.points[item.id]
		var residual: Array = []
		for axis in 3:
			var delta: float = fit.enu_m[axis] - item.position_enu_m[axis]
			if absf(delta - BIAS[axis]) > 1e-7:
				_fail("Estimated navigation bias disappeared: " + item.id)
				return
			residual.append(delta)
		# A synthetic held-out comparison; coordinates were not given to the estimator.
		if check_sample % 3 == 0:
			residuals.append(residual)
		check_sample += 1
	var evidence := {"resolved_ids": both.points.keys(), "usable_images": [],
		"check_residuals_enu_m": residuals, "privacy_redacted": true, "format_valid": true}
	evidence.usable_images.resize(24)
	evidence.usable_images.fill(true)
	var review := QC.review(evidence)
	if not review.approved or absf(review.absolute_rmse_m - sqrt(0.14)) > 1e-7:
		_fail("Independent software check did not see the known positioning bias")
		return
	var conflict: Dictionary = first[0].duplicate(true)
	conflict.origin[0] += 1.0
	if Inventory.reconstruct(first + [conflict]).status != "invalid_evidence":
		_fail("Conflicting provenance must fail closed")
		return
	var distant := [
		{"sample_id":"a", "feature_id":"manhole_01", "qualified":true, "origin":[-20,0,0], "direction":[20,300,0]},
		{"sample_id":"b", "feature_id":"manhole_01", "qualified":true, "origin":[20,0,0], "direction":[-20,300,0]},
	]
	if not Inventory.reconstruct(distant).points.is_empty():
		_fail("The original two-ray forward range limit was not enforced")
		return
	print("GSA_OTA_HIST02_OBSERVED_RAY_INVENTORY_PASS 12")
	quit(0)


func _observe(item: Dictionary, offset: Array, identifier: String) -> Dictionary:
	var target: Array = item.position_enu_m
	var yaw := atan2(-float(offset[1]), -float(offset[0]))
	var co := cos(yaw)
	var si := sin(yaw)
	var east := -float(offset[0])
	var north := -float(offset[1])
	# Camera +x right, +y down, +z forward; body heading is yaw from ENU +east.
	var pixel := Camera.project(K, [east * si - north * co, 1.4, east * co + north * si])
	var look: Array = Camera.ray(K, pixel.pixel).direction
	return {"sample_id": identifier + "-" + item.id, "feature_id": item.id, "qualified": true,
		"origin": [target[0] + offset[0] + BIAS[0], target[1] + offset[1] + BIAS[1],
			target[2] + offset[2] + 1.4 + BIAS[2]],
		"direction": [co * look[2] + si * look[0], si * look[2] - co * look[0], -look[1]]}


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
