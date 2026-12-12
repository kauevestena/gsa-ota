extends SceneTree

const Wardrobe = preload("res://street/street_wardrobe.gd")
const MISSING := "res://street/missing_torso_atlases.zst"
const CORRUPT := "user://torso-bank-corrupt.zst"


func _initialize() -> void:
	var rows := Wardrobe._read_torso_bank(Wardrobe.TORSO_BANK_PATH)
	if rows.size() != 6 or not Wardrobe._read_torso_bank(MISSING).is_empty():
		_fail("Torso bank inventory or missing-file fallback changed")
		return
	var bytes := FileAccess.get_file_as_bytes(Wardrobe.TORSO_BANK_PATH)
	bytes[0] ^= 1
	var file := FileAccess.open(CORRUPT, FileAccess.WRITE)
	if file == null:
		_fail("Could not write damaged-bank fixture")
		return
	file.store_buffer(bytes)
	file.close()
	var rejected := Wardrobe._read_torso_bank(CORRUPT).is_empty()
	DirAccess.remove_absolute(CORRUPT)
	if not rejected:
		_fail("Torso bank accepted a corrupt asset")
		return

	for key in rows:
		var authored := Wardrobe._paint_torso(key[0], key[1], key[2])
		var expected := authored.get_data()
		if expected != rows[key] or not _exact_texture(key, expected) or Wardrobe._torso_bank.has(key):
			_fail("A stock torso differed by pixels, mips, ownership or cache consumption")
			return
		if key[1] == 2:
			var raised := 0.0
			var tucked := 0.0
			for x in range(68, 77):
				for offset in range(-1, 2):
					raised += authored.get_pixel(x, 75 + offset).get_luminance()
					tucked += authored.get_pixel(x, 82 + offset).get_luminance()
			if (raised - tucked) / 27.0 < 0.055:
				_fail("The dock apron's lower fold lost its raised edge and recessed trough")
				return
			print("GSA_OTA_DOCK_APRON_FOLD_PASS")
	var custom := [Color("#6c418a"), 3, false]
	if not _exact_texture(custom, Wardrobe._paint_torso(custom[0], custom[1], custom[2]).get_data()):
		_fail("Custom torso did not use procedural painting")
		return
	# An unavailable file must also fall back for a normally authored key.
	Wardrobe._torso_patterns.clear()
	Wardrobe._torso_bank = Wardrobe._read_torso_bank(MISSING)
	Wardrobe._torso_bank_checked = true
	var first: Array = rows.keys()[0]
	if not _exact_texture(first, rows[first]):
		_fail("Missing torso bank changed the procedural stock result")
		return
	print("GSA_OTA_TORSO_BANK_EXACT_PASS ", rows.size())
	quit()


func _exact_texture(key: Array, expected: PackedByteArray) -> bool:
	var a := Wardrobe.texture(key[0], key[1], key[2])
	var b := Wardrobe.texture(key[0], key[1], key[2])
	var image := a.get_image()
	return a == b and image.get_size() == Vector2i(96, 96) and image.get_format() == Image.FORMAT_RGB8 \
		and image.has_mipmaps() and image.get_data() == expected


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
