extends SceneTree
const Detours = preload("res://science/city_detour_reference.gd")


func _initialize() -> void:
	var f: Dictionary = Detours.CASES.data
	if f.original_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or f.route_cases.size() != 7 \
			or f.timing_cases.size() != 4 or f.calm_cases.size() != 3:
		_fail("Wrong original city event fixture or count")
		return
	for row: Dictionary in f.route_cases:
		var got := Detours.candidate(f.directed_segments, row)
		if row.expected_route == null:
			if not got.is_empty():
				_fail(row.id + " sealed the only route")
				return
		elif got.is_empty() or got.route != row.expected_route \
				or got.duration_s != row.expected_duration_s or got.warning_lead_s != row.warning_lead_s:
			_fail(row.id + " changed the original route or warning/event values")
			return
	for row: Dictionary in f.timing_cases:
		var got := Detours.after(row.events, row.elapsed_s)
		if got.active != row.expected_active or got.closures != row.expected_closures:
			_fail(row.id + " changed the expiry or overlapping closure")
			return
	for row: Dictionary in f.calm_cases:
		var got := Detours.protection(row.calm_contract, row.calm_city, row.elapsed_s)
		if got.elapsed_s != row.elapsed_s or got.spectacle_only != row.spectacle_only \
				or got.threat != row.threat or got.hostile_stress != row.hostile_stress:
			_fail(row.id + " changed the original prepared calm state")
			return
	print("GSA_OTA_ORIGINAL_CITY_DETOUR_REFERENCE_PASS 14")
	var trace: Dictionary = Detours.LIFECYCLE.data
	if trace.source.revision != "1f7aa32c804eb4b7e59c6071059f27b480e4560a" or trace.source.blob != "97e220a07d8bf24a9295573a9f573d916bee89fa" or trace.steps.size() != 10:
		return _fail("Wrong lifecycle source")
	var ex := Detours.new_lifecycle()
	for row: Dictionary in trace.steps:
		var before := var_to_bytes(row.input)
		var projected := ex.apply(row.operation,row.input)
		var expected := {"result":row.result,"city":row.city,"active":row.active,"closures":row.closures,"records":row.records}
		if not _same(projected, expected) or var_to_bytes(row.input) != before:
			return _fail("Lifecycle mismatch: "+str(row.operation)+" "+str(projected))
	var frozen := var_to_bytes(ex.snapshot())
	for invalid: Array in [["step",{"dt_s":-1}],["step",{"dt_s":NAN}],["set_city",{"enabled":1}],
		["start",{"id":"bad","kind":"pigeon-flock","closed":["unknown"],"duration_s":10,"calm_contract":false}],
		["start",{"id":"pigeons","kind":"pigeon-flock","closed":[],"duration_s":1,"calm_contract":false}]]:
		if not ex.apply(invalid[0],invalid[1]).is_empty() or var_to_bytes(ex.snapshot()) != frozen:
			return _fail("Invalid mutation")
	var copy := ex.snapshot()
	copy.records[0][2] = 999
	if var_to_bytes(ex.snapshot()) != frozen or not Detours.new_lifecycle().snapshot().records.is_empty():
		return _fail("Projection leaked state")
	if not _same(Detours.lifecycle_example(),{"calm_s":21,"clutter":.035,"end_s":120}):
		return _fail("Prepared example mismatch")
	print("GSA_OTA_CITY_EVENT_LIFECYCLE_PASS 10 5")
	quit()


func _same(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i],b[i]):
				return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key in a:
			if not b.has(key) or not _same(a[key],b[key]):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return float(a) == float(b)
	return a == b


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
