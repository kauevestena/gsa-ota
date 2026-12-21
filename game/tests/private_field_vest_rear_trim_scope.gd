extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var stock = bytes_to_var(FileAccess.get_file_as_bytes(args[0]).decompress(221480, FileAccess.COMPRESSION_ZSTD))
	var candidate = bytes_to_var(FileAccess.get_file_as_bytes(args[1]).decompress(221480, FileAccess.COMPRESSION_ZSTD))
	if not stock is Dictionary or not candidate is Dictionary or stock.size() != 6 or candidate.size() != 6:
		_fail("Expected the six exact atlas rows"); return
	var changed := 0
	for key in stock:
		if not key[2]:
			if stock[key] != candidate[key]:
				_fail("A resident texture changed"); return
			continue
		var a := Image.create_from_data(96, 96, true, Image.FORMAT_RGB8, stock[key])
		var b := Image.create_from_data(96, 96, true, Image.FORMAT_RGB8, candidate[key])
		for y in 96:
			for x in 96:
				if a.get_pixel(x, y) == b.get_pixel(x, y):
					continue
				if x < 12 or x > 35 or y < 23 or y > 68:
					_fail("The finishing changed pixels outside existing rear binding"); return
				changed += 1
	if changed < 115:
		_fail("Missing back trim change"); return
	print("GSA_OTA_PRIVATE_FIELD_VEST_REAR_TRIM_SCOPE_PASS ", changed)
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
