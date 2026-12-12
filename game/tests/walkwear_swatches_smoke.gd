extends SceneTree

const Wardrobe = preload("res://street/street_wardrobe.gd")
const MISSING := "res://street/missing_walkwear_swatches.zst"
const CORRUPT := "user://walkwear-bank-corrupt.zst"


func _initialize() -> void:
	var rows := Wardrobe._read_walkwear(Wardrobe.WALKWEAR_PATH)
	if rows.size() != 8 or not Wardrobe._read_walkwear(MISSING).is_empty():
		_fail("Incorrect walkwear bank inventory or missing-file response")
		return
	var data := FileAccess.get_file_as_bytes(Wardrobe.WALKWEAR_PATH)
	data[data.size() / 2] ^= 1
	var file := FileAccess.open(CORRUPT, FileAccess.WRITE)
	if file == null:
		_fail("Could not write damaged bank fixture")
		return
	file.store_buffer(data)
	file.close()
	var ok := Wardrobe._read_walkwear(CORRUPT).is_empty()
	DirAccess.remove_absolute(CORRUPT)
	if not ok:
		_fail("Accepted corrupt walkwear data")
		return
	for key in rows:
		var expected := _paint(key)
		if expected.get_data() != rows[key] or not _exact(key, expected) or Wardrobe._walkwear.has(key):
			_fail("Walkwear image, mip chain, cache identity or consumption differed")
			return
	var custom := [["dock", Color("#714235")], ["track", Color("#644886")],
		["trousers", Color("#524678"), 3, false, Color("#996752")],
		["trousers", Color("#524678"), 3, false, Color.TRANSPARENT]]
	# Same palette but different shorts treatment must remain distinct.
	for key in custom:
		if not _exact(key, _paint(key)):
			_fail("Custom walkwear did not retain the original paint route")
			return
	Wardrobe._trouser_patterns.clear()
	Wardrobe._dock_sleeves.clear()
	Wardrobe._track_sleeves.clear()
	Wardrobe._walkwear = Wardrobe._read_walkwear(MISSING)
	Wardrobe._walkwear_checked = true
	for key in rows:
		if not _exact(key, _paint(key)):
			_fail("Absent bank changed an original swatch")
			return
	print("GSA_OTA_WALKWEAR_SWATCHES_EXACT_PASS 8")
	quit()


func _paint(key: Array) -> Image:
	match key[0]:
		"dock": return Wardrobe._paint_dock_sleeve(key[1])
		"track": return Wardrobe._paint_track_sleeve(key[1])
		_: return Wardrobe._paint_trousers(key[1], key[2], key[3], key[4])


func _texture(key: Array) -> ImageTexture:
	match key[0]:
		"dock": return Wardrobe.dock_sleeve_texture(key[1])
		"track": return Wardrobe.track_sleeve_texture(key[1])
		_: return Wardrobe.trouser_texture(key[1], key[2], key[3], key[4])


func _exact(key: Array, expected: Image) -> bool:
	var first := _texture(key)
	var repeat := _texture(key)
	var actual := first.get_image()
	return first == repeat and actual.get_size() == expected.get_size() \
		and actual.get_format() == Image.FORMAT_RGB8 and actual.has_mipmaps() and actual.get_data() == expected.get_data()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
