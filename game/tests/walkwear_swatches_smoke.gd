extends SceneTree

const Wardrobe = preload("res://street/street_wardrobe.gd")
const MISSING := "res://street/missing_walkwear_swatches.zst"
const CORRUPT := "user://walkwear-bank-corrupt.zst"


func _initialize() -> void:
	var rows := Wardrobe._read_walkwear(Wardrobe.WALKWEAR_PATH)
	if rows.size() != 11 or not Wardrobe._read_walkwear(MISSING).is_empty():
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
		if key[0] == "trousers" and key[3]:
			if not _field_gusset(expected):
				_fail("Survey cargo pocket needs continuous piping and folded corners")
				return
			print("GSA_OTA_SURVEY_CARGO_GUSSET_PASS")
		if key[0] == "trousers" and key[2] == 3 and key[4].a > 0.0:
			if not _track_crew_sock(expected,key[4]):
				_fail("Track sock lost its ribbed cuff, two-tone bands or exposed calf")
				return
			print("GSA_OTA_TRACK_CREW_SOCK_PASS")
		if key[0] == "trousers" and key[2] == 0 and not key[3]:
			var ridge := expected.get_pixel(48, 60).get_luminance()
			var under := expected.get_pixel(48, 64).get_luminance()
			var edge := expected.get_pixel(61, 60).get_luminance()
			if ridge - under < 0.10 or ridge < edge + 0.05 or under > edge - 0.03:
				_fail("Work denim needs a local compression fold rather than a full-width band")
				return
			print("GSA_OTA_WORK_DENIM_BREAK_PASS")
		if key[0] == "trousers" and key[2] == 2 and not key[3]:
			var ridge := expected.get_pixel(48, 45).get_luminance()
			var crease := expected.get_pixel(48, 48).get_luminance()
			var edge := expected.get_pixel(37, 47).get_luminance()
			var edge_low := expected.get_pixel(37, 50).get_luminance()
			var pocket := expected.get_pixel(49, 30).get_luminance()
			if ridge - crease < 0.08 or ridge < edge + 0.045 or absf(edge - edge_low) > 0.035 					or pocket > crease - 0.045:
				_fail("Dock canvas needs a tapered ridge, shaded crease and separate pocket")
				return
			print("GSA_OTA_DOCK_CANVAS_KNEE_FOLD_PASS")
		if key[0] == "coat":
			var cuff := expected.get_pixel(24, 45).get_luminance()
			var lip := expected.get_pixel(24, 43).get_luminance()
			var outer := expected.get_pixel(5, 25).get_luminance()
			var inner := expected.get_pixel(24, 25).get_luminance()
			if cuff < lip + 0.115 or outer < inner + 0.035:
				_fail("The coat must keep a muted worn bend and a separate turned cuff")
				return
			print("GSA_OTA_WORK_COAT_CANVAS_SLEEVE_PASS")
		if key[0] == "field":
			var cuff := expected.get_pixel(24, 45).get_luminance()
			var lip := expected.get_pixel(24, 43).get_luminance()
			var crease := expected.get_pixel(5, 37).get_luminance()
			var ridge := expected.get_pixel(5, 32).get_luminance()
			if cuff - lip < 0.12 or ridge - crease < 0.09:
				_fail("Field sleeve needs a folded cuff and local compression ridge")
				return
			print("GSA_OTA_FIELD_SLEEVE_FABRIC_PASS")
		if key[0] == "quilt":
			if expected.get_pixel(0,33).get_luminance() - expected.get_pixel(0,37).get_luminance() < 0.10 					or expected.get_pixel(0,20).get_luminance() - expected.get_pixel(2,20).get_luminance() < 0.03 					or expected.get_pixel(0,44).get_luminance() - expected.get_pixel(2,44).get_luminance() < 0.025 					or expected.get_pixel(0,20).get_luminance() - expected.get_pixel(0,47).get_luminance() < 0.08:
				_fail("Quilt sleeve needs curved compression folds, knit ribs and a separate cuff")
				return
			print("GSA_OTA_QUILT_SLEEVE_FABRIC_PASS")
		if expected.get_data() != rows[key] or not _exact(key, expected) or Wardrobe._walkwear.has(key):
			_fail("Walkwear image, mip chain, cache identity or consumption differed")
			return
	var custom := [["quilt", Color("#6c7479")], ["field", Color("#5e6343")], ["coat", Color("#775145")], ["dock", Color("#714235")], ["track", Color("#644886")],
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
	Wardrobe._coat_sleeves.clear()
	Wardrobe._field_sleeves.clear()
	Wardrobe._quilt_sleeves.clear()
	Wardrobe._walkwear = Wardrobe._read_walkwear(MISSING)
	Wardrobe._walkwear_checked = true
	for key in rows:
		if not _exact(key, _paint(key)):
			_fail("Absent bank changed an original swatch")
			return
	print("GSA_OTA_WALKWEAR_SWATCHES_EXACT_PASS 9") # All nine historical entries were checked above.
	print("GSA_OTA_FIELD_SLEEVE_BANK_EXACT_PASS 10")
	print("GSA_OTA_QUILT_SLEEVE_BANK_EXACT_PASS 11")
	quit()


func _field_gusset(image: Image) -> bool:
	# Both sides of the seam use the same folded flap. Keep it above
	# the narrow shadow opening, not fused to the rest of the pocket.
	var flap := image.get_pixel(2, 23)
	var opening := image.get_pixel(2, 26).get_luminance()
	if flap != image.get_pixel(61, 23) or flap.get_luminance() < opening + 0.16:
		return false
	if image.get_pixel(10, 41) == image.get_pixel(10, 39):
		return false
	var bead := image.get_pixel(2, 39).get_luminance()
	return bead > image.get_pixel(11, 39).get_luminance() + 0.015


func _track_crew_sock(image: Image, skin: Color) -> bool:
	# Around the whole leg, the original short hem and a bare calf
	# precede a two-band knit cuff, not full trousers or bright shoes.
	for x in range(0,64,4):
		var calf := image.get_pixel(x,57)
		var dark_upper := image.get_pixel(x,66)
		var light := image.get_pixel(x,67)
		var dark_lower := image.get_pixel(x,70)
		var knit := image.get_pixel(x,73)
		if absf(calf.r-skin.r) > 0.055 or absf(calf.g-skin.g) > 0.055:
			return false
		if light.get_luminance() < dark_upper.get_luminance() + 0.14:
			return false
		if knit.get_luminance() < dark_lower.get_luminance() + 0.14:
			return false
		if absf(knit.get_luminance()-image.get_pixel(x+2,73).get_luminance()) < 0.006:
			return false
	return true


func _paint(key: Array) -> Image:
	match key[0]:
		"dock": return Wardrobe._paint_dock_sleeve(key[1])
		"track": return Wardrobe._paint_track_sleeve(key[1])
		"coat": return Wardrobe._paint_coat_sleeve(key[1])
		"field": return Wardrobe._paint_field_sleeve(key[1])
		"quilt": return Wardrobe._paint_quilt_sleeve(key[1])
		_: return Wardrobe._paint_trousers(key[1], key[2], key[3], key[4])


func _texture(key: Array) -> ImageTexture:
	match key[0]:
		"dock": return Wardrobe.dock_sleeve_texture(key[1])
		"track": return Wardrobe.track_sleeve_texture(key[1])
		"coat": return Wardrobe.coat_sleeve_texture(key[1])
		"field": return Wardrobe.field_sleeve_texture(key[1])
		"quilt": return Wardrobe.quilt_sleeve_texture(key[1])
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

