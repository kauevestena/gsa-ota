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
	quit()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
