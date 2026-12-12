extends SceneTree
## After importing, run the pinned Godot with --headless --path game --script this file,
## then -- and one output bank path. Update lengths and digest in street_head_detail_bank.gd.
const H = preload("res://street/street_human.gd")
const Face = preload("res://street/street_face.gd")
const Ear = preload("res://street/street_ear.gd")
const SKINS := [Color("#a67f61"),Color("#ae8065"),Color("#825a4b"),Color("#b28465"),Color("#855942"),Color("#b79471")]
func _initialize()->void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output head-detail bank path")
		quit(1)
		return
	var ears := {}
	for i in SKINS.size():
		ears[[i,SKINS[i]]] = Ear._paired_arrays(i,SKINS[i])
	var row: Vector4 = H.HEADS[0]
	var scalp: PackedVector3Array = Face.mesh_and_probe_triangles(row.z,row.w,0,SKINS[0])[1]
	var hair := Color("#392f2b")
	var fitted := Face._fit_nape_samples(scalp,hair,SKINS[0])
	var raw := var_to_bytes([ears,[scalp,hair,SKINS[0],fitted]])
	var bytes := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(args[0],FileAccess.WRITE)
	if file == null or bytes.is_empty():
		push_error("Cannot write head-detail bank")
		quit(2)
		return
	file.store_buffer(bytes)
	file.close()
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	print("HEAD_DETAIL_DATA ",scalp.size()," ",raw.size()," ",bytes.size()," ",h.finish().hex_encode())
	quit()
