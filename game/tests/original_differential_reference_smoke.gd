extends SceneTree

const Reference = preload("res://science/original_differential_reference.gd")
const Rental = preload("res://science/original_dgnss_base_rental.json")
const Rover = preload("res://science/original_dgnss_rover_gates.json")
const Ppk = preload("res://science/original_ppk_preflight.json")
const Controls = preload("res://science/original_ppk_control_gate.json")

func _initialize() -> void:
	_run.call_deferred()

func _matches(actual: Dictionary, expected: Dictionary) -> bool:
	if actual.size() != expected.size():
		return false
	for key in expected:
		if not actual.has(key):
			return false
		var a: Variant = actual[key]
		var b: Variant = expected[key]
		if a is float or a is int:
			if not (b is float or b is int) or absf(float(a) - float(b)) > 1e-8:
				return false
		elif a != b:
			return false
	return true

func _array_matches(actual: Array, expected: Array) -> bool:
	if actual.size() != expected.size():
		return false
	for i in actual.size():
		if absf(float(actual[i]) - float(expected[i])) > 1e-8:
			return false
	return true

func _run() -> void:
	var rental: Dictionary = Rental.data
	var rover: Dictionary = Rover.data
	var ppk: Dictionary = Ppk.data
	var controls: Dictionary = Controls.data
	for fixture in [rental, rover, ppk, controls]:
		assert(fixture.source.revision == "bb4b6fc15fde66c893e6b1059a47b3425388e0f4")
	var frozen := [JSON.stringify(rental), JSON.stringify(rover), JSON.stringify(ppk), JSON.stringify(controls)]
	assert(rental.rental_cases.size() == 11 and rental.sample_cases.size() == 11)
	for c: Dictionary in rental.rental_cases:
		assert(_matches(Reference.rental(c), c.expected), c.id)
	for c: Dictionary in rental.sample_cases:
		assert(Reference.recording(rental.prepared_mark, c) == c.expected_recorded, c.id)
	var corr: Dictionary = rental.correction_example
	assert(_array_matches(Reference.base_correction(corr.known_position_enu, corr.measured_position_enu), corr.expected_correction_enu))
	assert(rover.cases.size() == 12)
	for c: Dictionary in rover.cases:
		assert(_matches(Reference.rover_gate(rover.prepared_mark, rover.prepared_mark.mark_id, c), c.expected), c.id)
	var z: Dictionary = rover.zero_horizontal_correction
	assert(_array_matches(Reference.zero_horizontal_example(rover.prepared_mark.known_enu, z.measured_rover_enu, z.base_correction_enu), z.expected_corrected_enu))
	assert(Reference.rover_gate(rover.prepared_mark, rover.mark_identity_mismatch.log_mark_id, {}).is_empty())
	assert(ppk.cases.size() == 14 and ppk.sigma_cases.size() == 6)
	for c: Dictionary in ppk.cases:
		assert(_matches(Reference.ppk_gate(c), c.expected), c.id)
	for c: Dictionary in ppk.sigma_cases:
		var sigma: Variant = Reference.ppk_sigma(c)
		assert(sigma != null and absf(sigma - c.expected_sigma_m) < 1e-10, c.id)
	assert(controls.cases.size() == 13)
	for c: Dictionary in controls.cases:
		assert(_matches(Reference.control_gate(c), c.expected), c.id)
	assert(Reference.control_gate(controls.invalid_non_reserved_sigma).is_empty())
	assert(Reference.rental({}).is_empty())
	assert(Reference.recording({}, {}) == null)
	assert(Reference.base_correction([INF, 2, 3], [1, 2, 3]).is_empty())
	assert(Reference.zero_horizontal_example([1, 2, 3], [2, 2, 3], [0, 0, 0]).is_empty())
	assert(Reference.ppk_gate({}).is_empty())
	assert(Reference.ppk_sigma({"profile_id":"gnss_ppk", "baseline_m":10000.001, "openness":0.8}) == null)
	assert(frozen == [JSON.stringify(rental), JSON.stringify(rover), JSON.stringify(ppk), JSON.stringify(controls)])
	print("GSA_OTA_ORIGINAL_DIFFERENTIAL_REFERENCE_PASS 23 14 20 14")
	quit()
