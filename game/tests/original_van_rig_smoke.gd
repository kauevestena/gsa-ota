extends SceneTree
const V = preload("res://science/original_van_rig.gd")
const FIXTURE = preload("res://science/original_van_rig.json")
func _initialize() -> void:
	var f: Dictionary = FIXTURE.data
	if f.source.revision != "1f7aa32c804eb4b7e59c6071059f27b480e4560a" or f.source.coordinator_blob != "07a165164925ec8ea8114bd7fe08dc144437b628" or not _same(V.mascot(),f.mascot_reference) or not _same(V.MOUNTS,f.mounted_navigation_rig):
		return _fail("source or mascot/mount reference")
	for row: Dictionary in f.configuration_cases:
		if not _same(V.configure(row.level),row):
			return _fail("configuration " + str(row.level))
	for row: Dictionary in f.fleet_cases:
		if V.preserves_fleet(row.owned) != row.preserves_all:
			return _fail("fleet")
	for row: Dictionary in f.replay_cases:
		var before := row.duplicate(true)
		if not _same(V.replay(row),row.expected) or row != before:
			return _fail("replay "+str(row.id)+" "+str(V.replay(row)))
	if not V.configure(5.5).is_empty() or not V.configure(-1).is_empty() or not V.replay({"distance_m":0}).is_empty() or not V.replay({"distance_m":1,"target_speed_mps":0}).is_empty():
		return _fail("invalid input")
	var mascot := V.mascot()
	mascot.injured = true
	if V.mascot().injured:
		return _fail("mascot alias")
	print("GSA_OTA_ORIGINAL_VAN_RIG_PASS 3 2 5 4")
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
