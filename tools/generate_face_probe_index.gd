extends SceneTree
const Face = preload("res://street/street_face.gd")
const Human = preload("res://street/street_human.gd")
const Probe = preload("res://street/face_skin_probe.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output face-probe bank path")
		quit(1)
		return
	var path := args[0]
	var rows := []
	for id in COMPLEXIONS.size():
		var shape: Vector4 = Human.HEADS[id]
		var mesh := Face._mesh_from_samples(Face._painted_shell(shape.z, shape.w, id, COMPLEXIONS[id]))
		var triangles := mesh.get_faces()
		var probe := Probe.new(triangles)
		rows.append([id, triangles, probe._bands, probe._bounds])
	var raw := var_to_bytes([Probe.BANK_VERSION, [Probe.BAND_SIZE, Probe.X_GUARD], rows])
	var zipped := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null or zipped.is_empty():
		push_error("Cannot write face-probe index bank")
		quit(2)
		return
	f.store_buffer(zipped)
	f.close()
	print("PROBE_BANK ", raw.size(), " ", zipped.size())
	quit()
