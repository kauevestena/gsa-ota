extends SceneTree

const Human = preload("res://street/street_human.gd")
const Footwear = preload("res://street/street_footwear.gd")


func _initialize() -> void:
	var h := Human.new()
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	h.surveyor = false
	var custom := h._authored_trouser_arrays(false, 0.1234, 0.275)
	if var_to_bytes(custom) != var_to_bytes(h._trouser_arrays(false, 0.1234, 0.275)) or Human._trouser_bank_checked:
		_fail(h, "custom fit did not use the procedural fitter")
		return
	h.surveyor = true
	for mirror: bool in [false, true]:
		if not _exact(h, mirror, Footwear.CUTS[0].z, 0.0):
			_fail(h, "survey cargo differs from the fitter")
			return
	h.surveyor = false
	for i in range(1, Human.TROUSER_BANK_DRAPE.size()):
		var collar: float = Footwear.CUTS[i].z
		var drape: float = Human.TROUSER_BANK_DRAPE[i]
		if not _exact(h, false, collar, drape):
			_fail(h, "civilian trousers differ from the fitter")
			return
		var a := h._trouser_arrays(false, collar, drape)
		if var_to_bytes(h._mirror_plain_trouser_samples(a)) != var_to_bytes(h._trouser_arrays(true, collar, drape)):
			_fail(h, "civilian mirror differs from the fitter")
			return
	if not Human._trouser_bank.is_empty() or Human._trouser_bank_remaining != 0 or not _exact(h, false, Footwear.CUTS[1].z, Human.TROUSER_BANK_DRAPE[1]):
		_fail(h, "consumed data did not drain and fall back")
		return
	var data := FileAccess.get_file_as_bytes(Human.TROUSER_BANK_PATH)
	data[73] ^= 8
	var f := FileAccess.open("user://trouser-bank-corrupt.zst", FileAccess.WRITE)
	if f == null:
		_fail(h, "could not create corrupt-bank fixture")
		return
	f.store_buffer(data)
	f.close()
	if not Human._read_trouser_bank("user://trouser-bank-corrupt.zst").is_empty() or not Human._read_trouser_bank("user://trouser-bank-missing.zst").is_empty():
		_fail(h, "corrupt or missing data was accepted")
		return
	h.free()
	print("GSA_OTA_TROUSER_BANK_EXACT_PASS 7")
	quit()


func _exact(h: Human, mirror: bool, collar: float, drape: float) -> bool:
	return var_to_bytes(h._authored_trouser_arrays(mirror, collar, drape)) == var_to_bytes(h._trouser_arrays(mirror, collar, drape))


func _fail(h: Node, message: String) -> void:
	h.free()
	push_error(message)
	quit(1)
