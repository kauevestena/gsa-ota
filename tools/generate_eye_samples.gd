extends SceneTree
const Human = preload("res://street/street_human.gd")
const Face = preload("res://street/street_face.gd")
const Probe = preload("res://street/face_skin_probe.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output eye bank path")
		quit(1)
		return
	var rows := []
	for id in 6:
		var profile: Vector4 = Human.HEADS[id]
		var h := Human.new()
		h.face_id = id
		h.skin = COMPLEXIONS[id]
		var face := Face._mesh_from_samples(Face._painted_shell(profile.z, profile.w, id, h.skin)).get_faces()
		var probe := Probe.new(face)
		var lift: float = [0.001, 0.0, 0.004, -0.002, 0.0, 0.005][id]
		var spacing: float = [0.033, 0.035, 0.034, 0.035, 0.036, 0.032][id]
		var y := 0.086 + lift * 0.3
		var eyes := []
		for side: float in [-1.0, 1.0]:
			var lid := h._eyelid_sample_arrays(side, spacing, y, probe)
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, lid)
			var facets := mesh.get_faces()
			var poses := []
			for step in range(-Human.EYE_STEPS, Human.EYE_STEPS + 1):
				var at := Vector2(side * spacing + float(step) * Human.IRIS_TRAVEL / Human.EYE_STEPS, y + 0.00015)
				poses.append([at, h._round_iris_sample_arrays(at, facets)])
			eyes.append([side, lid, facets, poses])
		rows.append([id, h.skin, spacing, y, face, eyes])
		h.add_child(h._body)
		h.add_child(h._leg_rig)
		h.free()
	var raw := var_to_bytes([Human.EYE_BANK_VERSION, [Human.EYE_STEPS, Human.IRIS_TRAVEL], rows])
	var compressed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if out == null or compressed.is_empty():
		push_error("Cannot write eye bank")
		quit(2)
		return
	out.store_buffer(compressed)
	out.close()
	print("EYE_BANK ", raw.size(), " ", compressed.size())
	quit()
