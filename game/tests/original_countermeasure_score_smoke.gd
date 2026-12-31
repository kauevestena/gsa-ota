extends SceneTree
const F16 = preload("res://science/original_f16_countermeasures.gd")
const Join = preload("res://science/original_countermeasure_score.gd")

func _initialize() -> void:
	if FileAccess.get_sha256("res://science/original_f16_countermeasures.json") != "8362576c319ba0995fedd4b6824653321ccee11f5d96cbcec9a67e64289eb010" or FileAccess.get_sha256("res://science/original_countermeasure_score_trace.json") != "b3d0d57d0efbb08f0813eeef53b759093c56030c78daeddb743434abe44472d9":
		_fail("Fixture digest mismatch"); return
	var cases: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://science/original_f16_countermeasures.json"))
	var trace: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://science/original_countermeasure_score_trace.json"))
	if not cases is Dictionary or not trace is Dictionary or cases.attention_cases.size() != 19 or cases.authorization_cases.size() != 9 or trace.steps.size() != 12:
		_fail("Fixtures missing"); return
	if cases.source.revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or trace.source.revision != "1f7aa32c804eb4b7e59c6071059f27b480e4560a":
		_fail("Incorrect provenance"); return
	for row: Dictionary in cases.attention_cases:
		var before := row.duplicate(true)
		if F16.attention(row) != row.expected or row != before:
			_fail("Attention: " + str(row.id)); return
	for row: Dictionary in cases.authorization_cases:
		var before := row.duplicate(true)
		if F16.authorization(row) != row.expected or row != before:
			_fail("Authorization: " + str(row.id)); return
	if F16.attention({}) != null or F16.authorization({}) != null:
		_fail("Invalid inputs accepted"); return
	var joined := Join.new()
	if not joined.configure(trace.zones):
		_fail("Configuration rejected"); return
	for row: Dictionary in trace.steps:
		var before := row.duplicate(true)
		var output: Variant = joined.advance(row)
		if not output is Dictionary or row != before or output.gain_multiplier != row.expected.gain_multiplier or output.suppressed != row.expected.suppressed or output.displayed_level != row.expected.displayed_level:
			_fail("Projection mismatch: " + str(row)); return
		for i: int in trace.zones.size():
			if output.zones[i] != {"zone_id": trace.zones[i], "score": row.expected.scores[i], "idle_s": row.expected.idle_s[i]}:
				_fail("Score mismatch: " + str(row)); return
	var snapshot := joined.snapshot()
	var detached := joined.snapshot()
	detached[0].score = 999
	if joined.snapshot() != snapshot:
		_fail("Aliased state"); return
	for mutation: Dictionary in [{"zone": ""}, {"dt_s": NAN}, {"active_capture": 1}, {"countermeasures": {}}]:
		var invalid: Dictionary = trace.steps[0].duplicate(true)
		invalid.merge(mutation, true)
		if joined.advance(invalid) != null or joined.snapshot() != snapshot:
			_fail("Invalid sample changed state"); return
	print("GSA_OTA_ORIGINAL_COUNTERMEASURE_SCORE_PASS 19 9 12 4")
	quit()

func _fail(message: String) -> void:
	printerr("Original countermeasure score: " + message)
	quit(1)
