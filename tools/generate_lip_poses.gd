extends SceneTree
const Human = preload("res://street/street_human.gd")
const Face = preload("res://street/street_face.gd")
const FaceProbe = preload("res://street/face_skin_probe.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output lip-pose bank path")
		quit(1)
		return
	var rows := {}
	var h := Human.new()
	for id in COMPLEXIONS.size():
		h.face_id = id
		h.skin = COMPLEXIONS[id]
		var z: Vector4 = Human.HEADS[id]
		var triangles := Face.mesh(z.z, z.w, id, h.skin).get_faces()
		var base := FaceProbe.new(triangles)
		rows[[id,z,h.skin,0.0]] = h._lip_sample_arrays(base, 0.0)
		if id > 0:
			var smile_probe := FaceProbe.new(h._face_fit_patch(triangles, 0.012, 0.045))
			for n in range(1, Human.SMILE_STEPS + 1):
				var step := float(n) / Human.SMILE_STEPS
				rows[[id,z,h.skin,step]] = h._lip_sample_arrays(smile_probe, step)
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	h.free()
	var raw := var_to_bytes(rows)
	var zip := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null or zip.is_empty():
		push_error("Cannot write lip-pose bank")
		quit(1)
		return
	file.store_buffer(zip)
	file.close()
	print("GSA_OTA_LIP_BANK_GENERATED %d %d %d" % [rows.size(), raw.size(), zip.size()])
	quit()
