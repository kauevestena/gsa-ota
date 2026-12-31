extends SceneTree

const Recovery = preload("res://science/gimbalina_recovery.gd")
const DATA := "res://campaign/gimbalina_recovery_cases.json"


func _initialize() -> void:
	var suite: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not suite is Dictionary or suite.schema_version != "0.1.0" \
			or suite.scope != "original_prepared_gimbalina_recovery" \
			or suite.original_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4":
		_fail("Missing original recovery cases")
		return
	var count := 0
	for trial: Dictionary in suite.cases:
		var state := Recovery.restore(trial.initial)
		for event: Dictionary in trial.steps:
			var previous := state.duplicate()
			var result: Dictionary
			if event.op == "restore":
				result = Recovery.restore(JSON.parse_string(JSON.stringify(state)))
			else:
				result = Recovery.step(state, event)
			if not _matches(result, event.expected) or state != previous or result.injured:
				_fail("Recovery disagreed on " + event.id)
				return
			state = result
			count += 1
	if count != 21 or not _rejects_invalid(suite.cases[0].initial):
		_fail("Incorrect case inventory or invalid inputs accepted")
		return
	print("GSA_OTA_ORIGINAL_GIMBALINA_RECOVERY_PASS 21")
	quit()


func _matches(actual: Dictionary, expected: Dictionary) -> bool:
	if actual.size() != expected.size():
		return false
	for key: String in expected:
		if not actual.has(key) or actual[key] != expected[key]:
			return false
	return true


func _rejects_invalid(initial: Dictionary) -> bool:
	for event: Dictionary in [{}, {"op":"startle","kind":"unknown"}, {"op":"tick","elapsed_s":INF,"resting":false},
			{"op":"tick","elapsed_s":0,"resting":false}, {"op":"tick","elapsed_s":1}]:
		if not Recovery.step(initial, event).is_empty():
			return false
	var invalid := initial.duplicate()
	invalid.injured = true
	if not Recovery.restore(invalid).is_empty():
		return false
	invalid.injured = false
	invalid.fled = true
	invalid.retreat_count = 0
	return Recovery.restore(invalid).is_empty()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
