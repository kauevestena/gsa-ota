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


func _sha256(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
