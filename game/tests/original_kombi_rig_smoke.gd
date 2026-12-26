extends SceneTree
const K = preload("res://science/original_kombi_rig.gd")
const FIXTURE = preload("res://science/original_kombi_rig.json")
func _initialize() -> void:
	var f: Dictionary = FIXTURE.data
	if f.source.revision != "1f7aa32c804eb4b7e59c6071059f27b480e4560a" or f.source.coordinator_blob != "c85745e45a21eb55b59e8eed8c7463dd26d90cb6" or not _same(K.MOUNTS,f.mounted_tactical_rig):
		return _fail("source/mounts")
	for row: Dictionary in f.configuration_cases:
		if not _same(K.configure(row),row.expected):
			return _fail(row.id)
	for row: Array in f.storage_cases:
		if K.units(row[0]) != int(row[1]):
			return _fail("storage")
	for row: Dictionary in f.corridor_cases:
		var before := row.duplicate(true)
		if not _same(K.replay(row),row.expected) or row != before:
			return _fail(row.id)
	if not K.configure({}).is_empty() or not K.replay({}).is_empty() or K.units(-1) != -1 or K.units(NAN) != -1:
		return _fail("invalid")
	print("GSA_OTA_ORIGINAL_KOMBI_RIG_PASS 5 7 8 4")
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
		return absf(float(a)-float(b)) < 1e-8
	return a == b
