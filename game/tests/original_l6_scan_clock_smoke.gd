extends SceneTree
const L=preload("res://science/original_l6_scan_clock.gd")
const F=preload("res://science/original_l6_scan_clock.json")
func _initialize() -> void:
	var f: Dictionary=F.data
	if FileAccess.get_sha256("res://science/original_l6_scan_clock.json")!="79fdd54b57664ac457b6bbce6a9808b797cc5693959144c63af7947981d6f26f":
		return _fail("fixture")
	for row: Dictionary in f.schedule_cases:
		var before:=row.duplicate(true)
		if not _same(L.schedule(row),row.expected) or row!=before:
			return _fail(row.id)
	for row: Dictionary in f.snapshot_cases:
		if not _same(L.nearest(row.query_s,row.snapshots),row.expected):
			return _fail(row.id)
	if not L.schedule({}).is_empty() or not L.nearest(0,[["bad",INF]]).is_empty() or not L.schedule({"render_fps":0}).is_empty():
		return _fail("invalid")
	print("GSA_OTA_ORIGINAL_L6_SCAN_CLOCK_PASS 8 8 3")
	quit()
func _fail(msg: String) -> void:
	printerr(msg)
	quit(1)
func _same(a: Variant,b: Variant) -> bool:
	if a is Array and b is Array:
		if a.size()!=b.size():return false
		for i in a.size():
			if not _same(a[i],b[i]):return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size()!=b.size():return false
		for k in a:
			if not b.has(k) or not _same(a[k],b[k]):return false
		return true
	if (a is int or a is float) and (b is int or b is float):return absf(float(a)-float(b))<1e-9
	return a==b
