extends SceneTree
## Bake only the original Street cast, with the same procedural builder used
## for fallback and custom faces. Regenerate with the pinned Godot build.

const Face = preload("res://street/street_face.gd")
const Human = preload("res://street/street_human.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output face shell bank path")
		quit(1)
		return
	var rows := []
	for id in COMPLEXIONS.size():
		var shape: Vector4 = Human.HEADS[id]
		var complexion: Color = COMPLEXIONS[id]
		rows.append([shape.z, shape.w, id, complexion,
			Face._painted_shell(shape.z, shape.w, id, complexion)])
	var raw := var_to_bytes([Face.FACE_BANK_VERSION, rows])
	var compressed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null or compressed.is_empty():
		push_error("Cannot write face shell bank")
		quit(1)
		return
	file.store_buffer(compressed)
	file.close()
	print("GSA_OTA_FACE_BANK_GENERATED %d %d" % [raw.size(), compressed.size()])
	quit()
