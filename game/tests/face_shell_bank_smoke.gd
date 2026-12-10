extends SceneTree

const Face = preload("res://street/street_face.gd")
const Human = preload("res://street/street_human.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]


func _initialize() -> void:
	var data_path := "user://face-shell-bank-rejected.zst"
	if FileAccess.file_exists(data_path):
		DirAccess.remove_absolute(data_path)
	if not Face._read_face_bank(data_path).is_empty():
		_fail("A missing bank did not fall back")
		return
	var changed := FileAccess.get_file_as_bytes(Face.FACE_BANK_PATH)
	if changed.size() != Face.FACE_BANK_PACKED_SIZE:
		_fail("The real packaged bank was not available")
		return
	changed[changed.size() >> 1] ^= 1
	var file := FileAccess.open(data_path, FileAccess.WRITE)
	if file == null:
		_fail("Could not create a diagnostic asset")
		return
	file.store_buffer(changed)
	file.close()
	var decoded := Face._read_face_bank(data_path)
	DirAccess.remove_absolute(data_path)
	if not decoded.is_empty():
		_fail("A same-size damaged bank was accepted")
		return
	# Every complete baked array and the submitted mesh match the original.
	# Live custom keys still use procedural data without taking any stock row.
	for key in [[1.015, 0.985, 0, COMPLEXIONS[0]], [1.0, 1.0, 0, Color("#ba8d70")]]:
		var expected := Face._mesh_from_samples(Face._painted_shell(key[0], key[1], key[2], key[3]))
		if not _same_surface(Face.mesh(key[0], key[1], key[2], key[3]), expected) or Face._bank.size() != COMPLEXIONS.size():
			_fail("A custom key consumed or substituted a stock shell")
			return
	var rows := Face._read_face_bank(Face.FACE_BANK_PATH)
	for id in COMPLEXIONS.size():
		var shape: Vector4 = Human.HEADS[id]
		var color: Color = COMPLEXIONS[id]
		var original := Face._painted_shell(shape.z, shape.w, id, color)
		if rows.size() != COMPLEXIONS.size() or rows[id] != [shape.z, shape.w, id, color, original]:
			_fail("A stock face shell changed: %d" % id)
			return
		var expected := Face._mesh_from_samples(original)
		var first := Face.mesh(shape.z, shape.w, id, color)
		var repeat := Face.mesh(shape.z, shape.w, id, color)
		if first == repeat or not _same_surface(first, expected) or not _same_surface(repeat, expected):
			_fail("A face shell changed or shared its mesh: %d" % id)
			return
	if not Face._bank.is_empty():
		_fail("A stock appearance skipped the bank or left its arrays retained")
		return
	Face._samples.clear()
	Face._bank = decoded
	Face._bank_checked = true
	# The production call must still work when there are no baked arrays.
	for key in [[1.0, 1.0, 0, COMPLEXIONS[0]], [1.015, 0.985, 0, COMPLEXIONS[0]], [1.0, 1.0, 0, Color("#ba8d70")]]:
		var expected := Face._mesh_from_samples(Face._painted_shell(key[0], key[1], key[2], key[3]))
		if not _same_surface(Face.mesh(key[0], key[1], key[2], key[3]), expected):
			_fail("The original fallback changed")
			return
	print("GSA_OTA_FACE_BANK_EXACT_PASS")
	quit()


func _same_surface(a: ArrayMesh, b: ArrayMesh) -> bool:
	return (a.get_surface_count() == 1 and a.get_aabb() == b.get_aabb()
		and a.surface_get_format(0) == b.surface_get_format(0)
		and a.surface_get_arrays(0) == b.surface_get_arrays(0))


func _fail(why: String) -> void:
	push_error(why)
	quit(1)
