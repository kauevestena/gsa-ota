extends SceneTree
const P = preload("res://science/original_pickup_rig.gd")
const FIXTURE = preload("res://science/original_pickup_rig.json")
func _initialize() -> void:
	var f: Dictionary = FIXTURE.data
	if f.source.revision != "1f7aa32c804eb4b7e59c6071059f27b480e4560a" or f.source.coordinator_blob != "3c06b37badac8e786f9a6729d9e18da5a11e7a01" or not _same(P.MOUNTS,f.mounted_navigation_rig):
		return _fail("source/mounts")
	for row: Dictionary in f.configuration_cases:
		if not _same(P.configure(row.level),row):
			return _fail("configuration")
	for row: Dictionary in f.step_cases:
		var before := row.duplicate(true)
		var actual := P.step(row)
		if actual.size() != row.expected.size() or row != before:
			return _fail("step fields")
		for key: String in row.expected:
			var expected: Variant = row.expected[key]
			if expected is float or expected is int:
				if absf(float(actual[key])-float(expected)) >= 1e-8:
					return _fail(row.id+":"+key)
			elif actual[key] != expected:
				return _fail(row.id+":"+key)
	if not P.configure(-1).is_empty() or not P.configure(5.5).is_empty() or not P.step({}).is_empty() or not P.step({"four_wheel_drive":false,"initial_speed_mps":0,"dt_s":0,"slope_rad":0,"surface_grip":1,"throttle":1}).is_empty():
		return _fail("invalid")
	print("GSA_OTA_ORIGINAL_PICKUP_RIG_PASS 3 5 4")
	quit()
func _fail(msg: String) -> void:
	printerr(msg)
	quit(1)

func _same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key: Variant in a:
			if not b.has(key) or not _same(a[key],b[key]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i],b[i]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	return a == b
