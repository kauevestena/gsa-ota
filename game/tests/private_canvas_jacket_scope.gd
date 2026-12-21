extends SceneTree
const RAW_SIZE := 221480
const WIDTH := 96

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		_fail("Request stock and candidate bank paths")
		return
	var a := _read(args[0])
	var b := _read(args[1])
	if a.size() != 6 or b.size() != 6:
		_fail("Expected six torso atlases")
		return
	var changed := 0
	for key in a:
		if not b.has(key):
			_fail("Atlas key changed")
			return
		if key[1] != 0 or key[2]:
			if a[key] != b[key]:
				_fail("An unrelated torso or mip changed")
				return
			continue
		var prior: PackedByteArray = a[key]
		var after: PackedByteArray = b[key]
		for y in WIDTH:
			for x in WIDTH:
				var i := (y * WIDTH + x) * 3
				if prior[i] == after[i] and prior[i+1] == after[i+1] and prior[i+2] == after[i+2]:
					continue
				if x < 4 or x > 44 or y < 5 or y > 71:
					_fail("Pixels changed outside the jacket back")
					return
				changed += 1
		var atlas := Image.create_from_data(96, 96, true, Image.FORMAT_RGB8, after)
		if atlas == null or changed < 700 or changed > 2000 or not atlas.has_mipmaps():
			_fail("Missing continuous canvas panel or complete mips")
			return
	print("GSA_OTA_PRIVATE_CANVAS_SCOPE_PASS ", changed)
	quit()

func _read(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path).decompress(RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	var rows: Variant = bytes_to_var(bytes)
	return rows if rows is Dictionary else {}

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
