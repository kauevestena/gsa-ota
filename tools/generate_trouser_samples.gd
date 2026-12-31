extends SceneTree
const Human = preload("res://street/street_human.gd")
const Footwear = preload("res://street/street_footwear.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var h := Human.new()
	var rows := []
	h.surveyor = true
	for mirror in [false, true]:
		rows.append(h._trouser_arrays(mirror, Footwear.CUTS[0].z, 0.0))
	h.surveyor = false
	for style in range(1, Human.TROUSER_BANK_DRAPE.size()):
		rows.append(h._trouser_arrays(false, Footwear.CUTS[style].z, Human.TROUSER_BANK_DRAPE[style]))
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	h.free()
	var raw := var_to_bytes(rows)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if out == null or packed.is_empty():
		quit(2)
		return
	out.store_buffer(packed)
	out.close()
	var sha :=HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(raw)
	print("TROUSER_GENERATE ", rows.size(), " ", raw.size(), " ", packed.size(), " ", sha.finish().hex_encode())
	quit()
