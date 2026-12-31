extends SceneTree
const Human = preload("res://street/street_human.gd")
const Face = preload("res://street/street_face.gd")
const Probe = preload("res://street/face_skin_probe.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var rows := []
	var h := Human.new()
	for id in COMPLEXIONS.size():
		h.face_id = id
		h.skin = COMPLEXIONS[id]
		h.surveyor = id == 0
		var z: Vector4 = Human.HEADS[id]
		var triangles := Face.mesh(z.z, z.w, id, h.skin).get_faces()
		var spacing: float = [0.033, 0.035, 0.034, 0.035, 0.036, 0.032][id]
		var lift: float = [0.001, 0.0, 0.004, -0.002, 0.0, 0.005][id]
		var shapes := h._compute_strokes(triangles, Probe.new(triangles, true), spacing, lift)
		rows.append([id, h.surveyor, spacing, lift, triangles, shapes])
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	h.free()
	var raw := var_to_bytes(rows)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	if f == null or packed.is_empty():
		quit(2)
		return
	f.store_buffer(packed)
	f.close()
	print("GSA_OTA_BROW_STROKE_BANK_GENERATED ", rows.size(), " ", raw.size(), " ", packed.size())
	quit()
