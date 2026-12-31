extends SceneTree

const Human = preload("res://street/street_human.gd")


func _initialize() -> void:
	var h := Human.new()
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	for i in Human.ARM_BANK_SLEEVES.size():
		var k: Vector4i = Human.ARM_BANK_SLEEVES[i]
		var a := h._sleeve_arrays(bool(k.x), bool(k.y), bool(k.z), bool(k.w))
		if var_to_bytes(Human._take_arm_bank(0, i)) != var_to_bytes(a):
			_fail(h, "sleeve differs from procedural data")
			return
	for i in Human.ARM_BANK_FOREARMS.size():
		var k: Array = Human.ARM_BANK_FOREARMS[i]
		var a := h._forearm_arrays(k[0], k[1], k[2])
		if var_to_bytes(Human._take_arm_bank(1, i)) != var_to_bytes(a):
			_fail(h, "forearm differs from procedural data")
			return
	if not Human._arm_bank.is_empty() or Human._arm_bank_remaining != 0 or not Human._take_arm_bank(0, 0).is_empty():
		_fail(h, "consumed bank was retained or reopened")
		return
	var data := FileAccess.get_file_as_bytes(Human.ARM_BANK_PATH)
	data[73] ^= 8
	var file := FileAccess.open("user://arm-bank-corrupt.zst", FileAccess.WRITE)
	if file == null:
		_fail(h, "could not create corrupt-bank fixture")
		return
	file.store_buffer(data)
	file.close()
	if not Human._read_arm_bank("user://arm-bank-corrupt.zst").is_empty() or not Human._read_arm_bank("user://arm-bank-absent.zst").is_empty():
		_fail(h, "corrupt or absent bank accepted")
		return
	h.variant = 2
	var shoulder := Node3D.new()
	h._body.add_child(shoulder)
	var cloth := StandardMaterial3D.new()
	h._clothed_arm(shoulder, cloth, cloth, 0.5, true)
	if var_to_bytes(Human._sleeve_samples[Vector4i(1, 0, 1, 0)]) != var_to_bytes(h._sleeve_arrays(true, false, true, false)) or \
			var_to_bytes(Human._forearm_samples[[true, false, 0.5]]) != var_to_bytes(h._forearm_arrays(true, false, 0.5)):
		_fail(h, "custom fitting did not fall back to procedural data")
		return
	h.free()
	print("GSA_OTA_ARM_BANK_EXACT_PASS 11")
	quit()


func _fail(human: Node, message: String) -> void:
	human.free()
	push_error(message)
	quit(1)
