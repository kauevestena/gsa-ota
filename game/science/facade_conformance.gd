extends SceneTree
## Fixture runner: capture truth and independent checks have separate consumers.
## The external evaluator, not this script, knows the expected snapshots.

const Capture := preload("res://science/facade_capture.gd")
const Contract := preload("res://science/facade_contract.gd")
const Quality := preload("res://science/facade_qc.gd")
const SUITE := "mms-facade/0.3.0"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
		_fail("Expected INPUT_JSON CHECK_JSON OUTPUT_JSON FULL_GIT_SHA")
		return
	var input_bytes := FileAccess.get_file_as_bytes(args[0])
	var check_bytes := FileAccess.get_file_as_bytes(args[1])
	var input: Variant = JSON.parse_string(input_bytes.get_string_from_utf8())
	var references: Variant = JSON.parse_string(check_bytes.get_string_from_utf8())
	if not input is Dictionary or input.get("suite") != SUITE or not references is Dictionary:
		_fail("Invalid facade fixture")
		return
	if not _custody_check():
		_fail("Facade observation custody check failed")
		return
	if not _pair_revision_check():
		_fail("Facade pair order or restored result changed")
		return
	if not _cell_revision_check():
		_fail("Facade cell ordering or rollback changed")
		return
	if not _pixel_custody_check():
		_fail("Fixed-calibration custody disagrees with the camera inverse")
		return
	var probes := _replay(input, references)
	if probes.is_empty():
		_fail("No facade evidence was produced")
		return
	var hash := _sha256(_sha256(input_bytes) + _sha256(check_bytes)).hex_encode()
	var output := FileAccess.open(args[2], FileAccess.WRITE)
	if output == null:
		_fail("Cannot open facade evidence")
		return
	output.store_string(JSON.stringify({"suite": SUITE, "implementation": "gsa-ota",
		"revision": args[3], "runtime": "Godot " + Engine.get_version_info().string,
		"input_sha256": hash, "probes": probes}, "\t", true, true) + "\n")
	output.close()
	quit()


func _replay(input: Dictionary, references: Dictionary) -> Dictionary:
	var session := Contract.new()
	var last_capture: Array[Dictionary] = []
	var probes: Dictionary = {}
	for index in range(input.steps.size()):
		var step: Dictionary = input.steps[index]
		var outcomes: Array[String] = []
		match step.op:
			"capture":
				last_capture.clear()
				for feature in Contract.FEATURES:
					var record := Capture.capture("%d-%s" % [index + 1, feature], feature,
						input.scene[feature], step.origin_m, step.velocity_mps, index + 1)
					if record.has("reason"):
						outcomes.append(record.reason)
					else:
						var outcome := session.submit(record)
						outcomes.append(outcome)
						if outcome == "accepted":
							last_capture.append(record)
			"repeat_last_capture":
				for record in last_capture:
					outcomes.append(session.submit(record.duplicate(true)))
			"reload":
				var restored := Contract.new()
				if not restored.restore_json(session.save_json()):
					return {}
				session = restored
				outcomes.append("restored")
			"deliver":
				var report := Quality.evaluate(session.process(), references)
				outcomes.append(session.settle(report.qc))
			_:
				return {}
		if step.has("probe"):
			var product := session.process()
			var report := Quality.evaluate(product, references)
			probes[step.probe] = {"outcomes": outcomes, "observations": product.total,
				"features": product.points.size(), "area_m2": product.area_m2,
				"qc": report.qc, "rmse_m": report.rmse_m, "settled": session.is_settled(),
				"ledger": session.ledger()}
	return probes


func _custody_check() -> bool:
	var contract := Contract.new()
	var observation := Capture.capture("test-a", "facade-a", [0.0, 12.0, 2.0],
		[0.0, 0.0, 1.15], [0.0, 0.0, 0.0], 1)
	if contract.submit(observation) != "accepted" or contract.submit(observation.duplicate(true)) != "duplicate":
		return false
	var conflicting := observation.duplicate(true)
	conflicting.pixel[0] += 2.0
	if contract.submit(conflicting) != "conflicting_id":
		return false
	var original := contract.save_json()
	var bad: Dictionary = JSON.parse_string(original)
	bad.observations.append(bad.observations[0])
	if contract.restore_json(JSON.stringify(bad)) or contract.save_json() != original:
		return false
	return contract.settle("approved") == "missing_features" and contract.ledger() == 0


func _pair_revision_check() -> bool:
	# The fourth view creates a diagonal equal to the previous best. Its
	# earlier first index wins the original ordered (i,j) search.
	var session := Contract.new()
	var corners := [[-2.0, -2.0, 1.15], [2.0, -2.0, 1.15],
		[-2.0, 2.0, 1.15], [2.0, 2.0, 1.15]]
	var observations: Array[Dictionary] = []
	for index in corners.size():
		var sample := Capture.capture("tie-%d" % index, "facade-a", [0.0, 12.0, 2.0],
			corners[index], [0.0, 0.0, 0.0], index)
		if sample.has("reason"):
			return false
		observations.append(sample)
	# Make the two equal diagonals yield different valid points.
	observations[3].pixel[0] += 0.1
	var first := Contract.Camera.triangulate(Capture.make_ray(observations[1]),
		Capture.make_ray(observations[2]))
	var second := Contract.Camera.triangulate(Capture.make_ray(observations[0]),
		Capture.make_ray(observations[3]))
	if first.get("ray_separation_m", INF) > 0.10 or second.get("ray_separation_m", INF) > 0.10 or \
			first.enu_m == second.enu_m:
		return false
	for index in 3:
		if session.submit(observations[index]) != "accepted":
			return false
	if session.process().points.get("facade-a") != first.enu_m:
		return false
	var before := session.save_json()
	if session.submit(observations[3]) != "accepted":
		return false
	var after := session.process()
	if after.points.get("facade-a") != second.enu_m:
		return false
	var exposed := session.process()
	exposed.points["facade-a"][0] += 10.0
	if session.process() != after:
		return false
	if session.restore_json("{}") or session.process() != after:
		return false
	# Evaluate the same decoded saved evidence; JSON round-trip can move
	# least-significant bits of a pixel even on the original implementation.
	var restored: Array = JSON.parse_string(before).observations
	var restored_first := Contract.Camera.triangulate(Capture.make_ray(restored[1]),
		Capture.make_ray(restored[2]))
	var restored_second := Contract.Camera.triangulate(Capture.make_ray(restored[0]),
		Capture.make_ray(observations[3]))
	if not session.restore_json(before) or session.process().points.get("facade-a") != restored_first.enu_m:
		return false
	var restored_product := after.duplicate(true)
	restored_product.points["facade-a"] = restored_second.enu_m
	return session.submit(observations[3]) == "accepted" and session.process() == restored_product


func _cell_revision_check() -> bool:
	var session := Contract.new()
	var first := Capture.capture("cells-first", "facade-a", [0.0, 12.0, 2.0],
		[0.0, 0.0, 1.15], [0.0, 0.0, 0.0], 1)
	if first.has("reason"):
		return false
	first.cells = [3, 1]
	var second := first.duplicate(true)
	second.id = "cells-second"
	second.cells = [2, 3]
	var unqualified := first.duplicate(true)
	unqualified.id = "cells-unqualified"
	unqualified.cells = [4]
	unqualified.qualified = false
	if session.submit(first) != "accepted" or session.submit(second) != "accepted" or \
			session.submit(unqualified) != "accepted":
		return false
	var prior := session.process()
	if prior.total != 3 or prior.qualified != 2 or prior.area_m2 != 3 or \
			prior.cell_ids["facade-a"] != [3, 1, 2]:
		return false
	var conflicting := second.duplicate(true)
	conflicting.cells = [4]
	if session.submit(conflicting) != "conflicting_id" or session.process() != prior:
		return false
	var new_view := first.duplicate(true)
	new_view.id = "cells-new"
	new_view.cells = [4]
	var rollback := session.capture_rollback()
	# An accepted observation not yet processed must also be discarded.
	if session.submit(new_view) != "accepted" or not rollback.call() or session.process() != prior:
		return false
	rollback = session.capture_rollback()
	if session.submit(new_view) != "accepted":
		return false
	var retained := session.process()
	if retained.cell_ids["facade-a"] != [3, 1, 2, 4] or retained.qualified != 3:
		return false
	var exposed := session.process()
	exposed.cell_ids["facade-a"].clear()
	return session.process() == retained and rollback.call() and session.process() == prior


func _pixel_custody_check() -> bool:
	var width: float = Capture.INTRINSICS.width
	var height: float = Capture.INTRINSICS.height
	var samples: Array = [
		[0.0, 0.0], [-0.0, -0.0], [width - 1e-9, height - 1e-9],
		PackedFloat64Array([width / 2.0, height / 2.0]), [0.0, 1e-300],
		[-1e-10, 0.0], [0.0, -1e-10], [width, 0.0], [0.0, height],
		[NAN, 0.0], [0.0, INF], [-INF, 0.0], [true, 0.0], ["2", 0.0],
		[], [0.0], [0.0, 0.0, 0.0], Vector2.ZERO, null,
	]
	for pixel: Variant in samples:
		var expected := not Contract.Camera.ray(Capture.INTRINSICS, pixel).has("reason")
		if Capture.accepts_pixel(pixel) != expected:
			return false
	return true


func _sha256(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
