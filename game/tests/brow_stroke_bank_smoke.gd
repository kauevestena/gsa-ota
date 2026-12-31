extends SceneTree
const Human = preload("res://street/street_human.gd")
const Face = preload("res://street/street_face.gd")
const Probe = preload("res://street/face_skin_probe.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

func _initialize() -> void:
	var h := Human.new()
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	var good := Human._read_brow_stroke_bank(Human.BROW_STROKE_BANK_PATH)
	if good.size() != 6:
		_fail(h, "no six bank rows")
		return
	var n := 0
	for item in good:
		var id: int = item[0]
		h.face_id = id
		h.skin = COMPLEXIONS[id]
		h.surveyor = id == 0
		var z: Vector4 = Human.HEADS[id]
		var triangles := Face.mesh(z.z, z.w, id, h.skin).get_faces()
		if var_to_bytes(triangles) != var_to_bytes(item[4]):
			_fail(h, "triangles different")
			return
		var proc := h._compute_strokes(triangles, Probe.new(triangles), item[2], item[3])
		if var_to_bytes(proc) != var_to_bytes(item[5]):
			_fail(h, "array witness different")
			return
		n += proc[0].size() + proc[1].size()
	# Change actual fit inputs; no false bank hits even with the same ID.
	var input: PackedVector3Array = good[0][4].duplicate()
	input[17].x += 0.001
	h.face_id = 0
	h.surveyor = true
	for disallowed in [[input, good[0][2], good[0][3]], [good[0][4], good[0][2] + 0.001, good[0][3]],
			[good[0][4], good[0][2], good[0][3] + 0.001]]:
		if not h._bank_brow_strokes(disallowed[0], disallowed[1], disallowed[2]).is_empty():
			_fail(h, "noncanonical fit unexpectedly supplied by bank")
			return
	var probe := Probe.new(input, true)
	if var_to_bytes(h._fitted_strokes(input, probe, good[0][2], good[0][3])) != 			var_to_bytes(h._compute_strokes(input, probe, good[0][2], good[0][3])):
		_fail(h, "changed triangle fallback differs from procedural data")
		return
	var data := FileAccess.get_file_as_bytes(Human.BROW_STROKE_BANK_PATH)
	data[73] ^= 8
	var f := FileAccess.open("user://corrupt-brow.zst", FileAccess.WRITE)
	f.store_buffer(data)
	f.close()
	if not Human._read_brow_stroke_bank("user://corrupt-brow.zst").is_empty() or not Human._read_brow_stroke_bank("user://absent.zst").is_empty():
		_fail(h, "corrupt or absent bank was accepted")
		return
	h.free()
	print("GSA_OTA_BROW_STROKE_BANK_EXACT_PASS ", n)
	quit()


func _fail(h: Node, why: String) -> void:
	h.free()
	push_error(why)
	quit(1)
