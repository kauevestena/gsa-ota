extends SceneTree
const Face = preload("res://street/street_face.gd")
const Human = preload("res://street/street_human.gd")
const Probe = preload("res://street/face_skin_probe.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

func triangles(id: int) -> PackedVector3Array:
	var shape: Vector4 = Human.HEADS[id]
	return Face._mesh_from_samples(Face._painted_shell(shape.z, shape.w, id, COMPLEXIONS[id])).get_faces()

func check(reference: Probe, tested: Probe) -> int:
	assert(tested._columns.is_empty())
	assert(reference._bands.keys() == tested._bands.keys())
	assert(reference._bounds.keys() == tested._bounds.keys())
	for y in reference._bands:
		assert(reference._bands[y].to_byte_array() == tested._bands[y].to_byte_array())
		assert(reference._bounds[y].to_byte_array() == tested._bounds[y].to_byte_array())
	var count := 0
	for y in range(-5, 31):
		for x in range(-8, 9):
			for delta in [-0.000001, 0.0, 0.000001]:
				var q := Vector3(x*Probe.COLUMN_SIZE+delta, y*Probe.BAND_SIZE+delta, 0)
				assert(reference.sample(q, 0.00145) == tested.sample(q, 0.00145))
				count += 1
		for x in [-1.25, 1.25]:
			var q := Vector3(x, y*Probe.BAND_SIZE, 0)
			assert(reference.sample(q, 0.003) == tested.sample(q, 0.003))
			count += 1
	assert(reference._columns == tested._columns)
	return count

func _initialize() -> void:
	var bytes := FileAccess.get_file_as_bytes(Probe.BANK_PATH)
	if bytes.size() == Probe.BANK_SIZE:
		bytes[73] ^= 8
		var file := FileAccess.open("user://face-probe-corrupt.zst", FileAccess.WRITE)
		if file == null:
			push_error("Cannot create corrupt face-probe fixture")
			quit(2)
			return
		file.store_buffer(bytes)
		file.close()
		assert(Probe._read_bank("user://face-probe-corrupt.zst").is_empty())
	assert(Probe._read_bank("user://face-probe-missing.zst").is_empty())
	var fallback := "fallback" in OS.get_cmdline_user_args()
	var unknown := Probe.new(triangles(0), true, 100)
	assert(not Probe._bank_checked)
	assert(not unknown._bands.is_empty())
	Probe._index_cache.clear()
	Probe._index_bytes = 0
	Probe._stage_bank(Probe._read_bank(Probe.BANK_PATH))
	Probe._bank_checked = true
	assert(Probe._bank.size() == (0 if fallback else 6))
	var count := 0
	for id in 6:
		var src := triangles(id)
		var typed_array: Dictionary = {} if fallback else Probe._bank[0][2]
		var indexed := Probe.new(src, true, id)
		if not fallback:
			assert(is_same(indexed._bands, typed_array))
			assert(Probe._bank.size() == 5 - id)
			assert(Probe._bank_bytes + Probe._index_bytes <= Probe.INDEX_BUDGET)
		count += check(Probe.new(src),indexed)
		var repeat := Probe.new(src, true, id)
		assert(repeat._columns.is_empty() and is_same(indexed._bands, repeat._bands))
	assert(Probe._bank.is_empty() and Probe._bank_bytes == 0 and Probe._index_cache.size() == 6)
	var initial_bytes := Probe._index_bytes
	assert(initial_bytes > 0 and initial_bytes < Probe.INDEX_BUDGET)
	if not fallback:
		# An art change with the original profile key must not accept stale geometry.
		Probe._stage_bank(Probe._read_bank(Probe.BANK_PATH))
		var mutated := triangles(0)
		mutated[0].x += 0.00001
		var row: Array = Probe._bank[0]
		var altered := Probe.new(mutated, true, 0)
		assert(Probe._bank.size() == 5 and not is_same(altered._bands,row[2]))
		count += check(Probe.new(mutated),altered)
		# Fill the existing cache with distinct ordinary triangle sets and prove
		# the consumed authored key is neither reloaded nor artificially retained.
		for i in 25:
			var tri := PackedVector3Array([Vector3(i * 0.001,0,-0.1),Vector3(0,0.009,-0.1),Vector3(0,0,-0.1)])
			Probe.new(tri, true)
		assert(Probe._index_cache.size() <= Probe.INDEX_LIMIT and Probe._index_bytes <= Probe.INDEX_BUDGET)
		assert(not Probe._index_cache.has(hash(triangles(0))))
		var rebuilt := Probe.new(triangles(0), true, 0)
		assert(not is_same(rebuilt._bands,row[2]))
		count += check(Probe.new(triangles(0)),rebuilt)
		# With unconsumed staged rows, original-cache payload wins rather
		# than retaining two representations or increasing its limit.
		Probe._index_cache.clear()
		Probe._index_bytes = 0
		Probe._stage_bank(Probe._read_bank(Probe.BANK_PATH))
		assert(Probe._bank_bytes == initial_bytes)
		var much := PackedVector3Array()
		for i in 14000:
			much.append_array(PackedVector3Array([Vector3(0,0,-0.1),Vector3(0.01,0.0001,-0.1),Vector3(0,0.0001,-0.1)]))
		var pressure := Probe.new(much, true)
		assert(not pressure._bands.is_empty() and Probe._bank.is_empty() and Probe._bank_bytes == 0)
		assert(Probe._index_bytes <= Probe.INDEX_BUDGET)
	print("FACE_PROBE_BANK_EXACT ",count, " initial_live_bytes=", initial_bytes, " fallback=", fallback)
	quit()
