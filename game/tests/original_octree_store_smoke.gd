extends SceneTree
const O=preload("res://science/original_octree_store.gd")
const F=preload("res://science/original_octree_store.json")
func _initialize() -> void:
	var f: Dictionary=F.data
	if FileAccess.get_sha256("res://science/original_octree_store.json")!="50b67dfff284c6ad0b04121668963975a1ff21e7f7d468616ba37baa6f50e206" or f.source.store_blob!="036ab44fb853e454438577f054226fde1667d7a3":
		return _fail("source")
	for r: Dictionary in f.chunk_cases:
		if not _same(O.chunks(r.samples),{"sizes":r.sizes,"bytes":r.bytes}):
			return _fail("chunks")
	for r: Dictionary in f.depth16_cases:
		if not _same(O.overflow(r.samples),{"primary":r.primary,"overflow_pages":r.overflow_pages}):
			return _fail("overflow")
	for r: Array in f.visual_budget_cases:
		if O.visual_budget(r[0])!=int(r[1]):
			return _fail("visual")
	var data:=O.serialize(f.records)
	if data.hex_encode()!=f.serialized_hex or O.digest(data)!=f.sha256:
		return _fail("record byte witness")
	data[0]=data[0]^255
	if O.digest(data)==f.sha256:
		return _fail("corruption")
	for box: Dictionary in f.scientific_box_cases:
		var ids: Array=[]
		for row: Array in f.records:
			if O.contains(row,box.min,box.max):ids.append(row[0])
		if not _same(ids,box.ids):
			return _fail("scientific box")
	var before: Dictionary=f.cache_case.duplicate(true)
	var replay:=O.replay(f.cache_case)
	if replay.size()!=7 or before!=f.cache_case:return _fail("cache shape")
	for i in replay.size():
		var r: Dictionary=f.cache_case.steps[i]
		if not _same(replay[i],{"mru":r.mru,"resident_bytes":r.resident_bytes,"evictions":r.evictions,"reloads":r.reloads}):
			return _fail("cache replay")
	if not O.chunks(-1).is_empty() or not O.overflow(.5).is_empty() or O.visual_budget(0)!=-1:
		return _fail("invalid")
	print("GSA_OTA_ORIGINAL_OCTREE_STORE_PASS 5 4 3 7 3 3")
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
	if (a is int or a is float) and (b is int or b is float):return float(a)==float(b)
	return a==b
