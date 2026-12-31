extends SceneTree
const Human = preload("res://street/street_human.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var h := Human.new()
	var s := []
	var f := []
	for k in Human.ARM_BANK_SLEEVES:
		var ar := h._sleeve_arrays(bool(k.x), bool(k.y), bool(k.z), bool(k.w))
		s.append(ar)
	for k in Human.ARM_BANK_FOREARMS:
		var ar := h._forearm_arrays(k[0], k[1], k[2])
		f.append(ar)
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	h.free()
	var raw := var_to_bytes([s, f])
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if out == null or packed.is_empty():
		quit(2)
		return
	out.store_buffer(packed)
	out.close()
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(raw)
	print("ARM_GENERATE ",s.size()," ",f.size()," ",raw.size()," ",packed.size()," ",sha.finish().hex_encode())
	quit()
