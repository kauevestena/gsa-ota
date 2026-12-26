extends SceneTree
const P = preload("res://science/original_calm_policy.gd")

func _initialize() -> void:
	var path := "res://science/original_calm_policy.json"
	if FileAccess.get_sha256(path) != "1b0b3477dc86c3efcef36665610de7ec67d7d41dc092c66d8686c912c8cffc2c":
		_fail("Fixture digest"); return
	var trace: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not trace is Dictionary or trace.scope != "original_calm_policy_coordinator_reference_only" or trace.steps.size() != 18:
		_fail("Fixture missing"); return
	var service := P.new()
	for row: Dictionary in trace.steps:
		var before: Dictionary = row.input.duplicate(true)
		var got: Variant = service.apply(row.operation,row.input)
		if not _equal(got,row.expected) or row.input != before:
			_fail("Trace mismatch: " + str(row.operation) + " " + str(got)); return
	var baseline := service.snapshot()
	var invalid := [["queue",{"event_id":""}],["register_dog",{"dog_id":"bad","distance_m":NAN}],
		["step_dog",{"dog_id":"no_dog","dt_s":1,"distance_m":0}],["set_city",{"enabled":1}],
		["set_contract",{"enabled":true,"reserved_area_id":0}]]
	for row: Array in invalid:
		if service.apply(row[0],row[1]) != null or service.snapshot() != baseline:
			_fail("Invalid case changed state"); return
	var detached := service.snapshot()
	detached.dogs[0].elapsed_s = 999
	if service.snapshot() != baseline or P.new().snapshot().pending_count != 0:
		_fail("State not independent"); return
	if P.prepared_example() != {"pending_before":2,"pending_protected":0,"dog_elapsed_s":2.5,
			"contract_still_protected":true,"old_events_released":0}:
		_fail("Example mismatch"); return
	print("GSA_OTA_ORIGINAL_CALM_POLICY_PASS 18 5")
	quit()

func _equal(a: Variant,b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return float(a)==float(b)
	if a is Array and b is Array:
		if a.size()!=b.size(): return false
		for i: int in a.size():
			if not _equal(a[i],b[i]): return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size()!=b.size(): return false
		for key: Variant in a:
			if not b.has(key) or not _equal(a[key],b[key]): return false
		return true
	return typeof(a)==typeof(b) and a==b

func _fail(message: String) -> void:
	printerr(message)
	quit(1)
