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
		if key[2]:
			var seam := authored.get_pixel(72, 68).get_luminance()
			var roll := authored.get_pixel(74, 68).get_luminance()
			var canvas := authored.get_pixel(80, 68).get_luminance()
			var zip_pull := authored.get_pixel(72, 39).get_luminance()
			var regular_zip := authored.get_pixel(72, 45).get_luminance()
			var hem := authored.get_pixel(72, 85).get_luminance()
			if roll - seam < 0.05 or canvas - roll < 0.15 or zip_pull - regular_zip < 0.23 \
					or zip_pull > 0.70 or hem - seam < 0.17:
				_fail("Vest fastening must have a matte fold, short pull and continuous hem")
				return
			print("GSA_OTA_FIELD_VEST_ZIP_FACING_PASS")
			var shoulder := authored.get_pixel(16, 27).get_luminance()
			var lower := authored.get_pixel(16, 59).get_luminance()
			var right_shoulder := authored.get_pixel(31, 27).get_luminance()
			var right_lower := authored.get_pixel(31, 59).get_luminance()
			var side_tab := authored.get_pixel(13, 64)
			var waist := authored.get_pixel(24, 65)
			var tape := Color("#b7ab84")
			var binding := tape.darkened(0.10).get_luminance()
			var old_luminance := tape.get_luminance()
			if absf(shoulder - binding) > 0.02 or absf(right_shoulder - binding) > 0.02 \
					or old_luminance - lower < 0.045 or old_luminance - right_lower < 0.045 \
					or absf(side_tab.b - waist.b) < 0.04:
				_fail("Rear shoulder binding must fade before separate waist tabs")
				return
			print("GSA_OTA_FIELD_VEST_REAR_TRIM_PASS")
		if key[1] == 0 and not key[2]:
			# The tee remains lighter than the neckline and the jacket's
			# near-side fold, but the exposed center should not read as a bib.
			var center := authored.get_pixel(72, 16).get_luminance()
			var neck := authored.get_pixel(72, 11).get_luminance()
			var seam := authored.get_pixel(80, 16).get_luminance()
			var facing := authored.get_pixel(82, 16).get_luminance()
			if center < 0.51 or center > 0.61 or center - neck < 0.09 \
					or center - seam < 0.055 or seam - facing < 0.12:
				_fail("The work jacket lost its recessed crewneck and separate facing")
				return
			print("GSA_OTA_WORK_JACKET_CREWNECK_PASS")
			var worn_yoke := authored.get_pixel(24, 18).get_luminance()
			var closed_back := authored.get_pixel(24, 38).get_luminance()
			var edge_tone := authored.get_pixel(6, 20).get_luminance()
			if worn_yoke < 0.40 or worn_yoke > 0.45 or worn_yoke - closed_back < 0.09 \
					or worn_yoke - edge_tone < 0.045:
				_fail("The faded canvas shoulder must still read as cloth above the closed back")
				return
			print("GSA_OTA_WORK_COAT_CANVAS_YOKE_PASS")
		if key[1] == 1:
			# The lining remains readable but is divided into a ribbed
			# neckline, a deeper opening, then the original metal pull.
			var knit := authored.get_pixel(72, 13).get_luminance()
			var rib := authored.get_pixel(72, 8).get_luminance()
			var deep_fold := authored.get_pixel(72, 25).get_luminance()
			var facing := authored.get_pixel(82, 10).get_luminance()
			var seam := authored.get_pixel(79, 9).get_luminance()
			if knit > 0.57 or knit - rib < 0.10 or knit - deep_fold < 0.13 or facing - seam < 0.18:
				_fail("The commuter needs a rounded knit opening and a distinct storm-collar facing")
				return
			print("GSA_OTA_COMMUTER_STORM_COLLAR_PASS")
			var above_left := authored.get_pixel(12, 18).get_luminance()
			var below_left := authored.get_pixel(12, 43).get_luminance()
			var above_right := authored.get_pixel(39, 20).get_luminance()
			var below_right := authored.get_pixel(39, 43).get_luminance()
			var below_hood := authored.get_pixel(24, 25).get_luminance()
			var plain_back := authored.get_pixel(24, 43).get_luminance()
			if minf(below_left - above_left, minf(below_right - above_right, plain_back - below_hood)) < 0.065:
				_fail("The waxed rear yoke must read around and beneath the original hood")
				return
			print("GSA_OTA_COMMUTER_STORM_YOKE_PASS")
		if key[1] == 2:
			var bib := authored.get_pixel(72, 42).get_luminance()
			var pocket := authored.get_pixel(72, 53).get_luminance()
			var back := authored.get_pixel(24, 65).get_luminance()
			if bib < 0.46 or bib > 0.55 or bib - pocket < 0.10 or back > 0.32:
				_fail("Dock apron needs a readable doubled front panel without lightening the back")
				return
			print("GSA_OTA_DOCK_APRON_BIB_PASS")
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
			var bib_thread := authored.get_pixel(72, 42)
			var lower_canvas := authored.get_pixel(72, 87)
			var side_canvas := authored.get_pixel(94, 87)
			if bib_thread.r - bib_thread.b < 0.090 or lower_canvas.r - lower_canvas.b < 0.040 \
					or lower_canvas.get_luminance() - side_canvas.get_luminance() < 0.080:
				_fail("The warm front canvas must continue below the pocket without tinting the slate sides")
				return
			print("GSA_OTA_DOCK_CANVAS_BIB_PASS")
		if key[1] == 3:
			var back_roll := authored.get_pixel(24, 17).get_luminance()
			var back_side := authored.get_pixel(5, 17).get_luminance()
			var chest_roll := authored.get_pixel(60, 18).get_luminance()
			var chest_tuck := authored.get_pixel(60, 32).get_luminance()
			var pipe_top := authored.get_pixel(24, 35).get_luminance()
			var pipe_crown := authored.get_pixel(24, 36).get_luminance()
			var pipe_under := authored.get_pixel(24, 38).get_luminance()
			var cloth := authored.get_pixel(24, 41).get_luminance()
			if back_roll - back_side < 0.03 or chest_roll - chest_tuck < 0.04 \
					or pipe_crown - pipe_top < 0.05 or pipe_crown - pipe_under < 0.10 \
					or back_roll - cloth < 0.19 or pipe_crown > 0.75:
				_fail("Track jacket needs round nylon and piping above its darker cloth")
				return
			print("GSA_OTA_TRACK_NYLON_YOKE_PASS")
		if key[1] == 4:
			# A wide roll of highlight reads at distance. Keep it attached
			# to the darker stitched row and taper it toward the side.
			var peak := authored.get_pixel(24, 49).get_luminance()
			var stitch := authored.get_pixel(24, 44).get_luminance()
			var side := authored.get_pixel(7, 49).get_luminance()
			var low := authored.get_pixel(24, 56).get_luminance()
			if peak <= 0.495 or peak >= 0.525 or peak - stitch < 0.155 or peak - stitch > 0.183 \
					or peak - side < 0.028 or peak - low < 0.13:
				_fail("Matte baffles need a rounded highlight and readable recessed stitches")
				return
			print("GSA_OTA_QUILTED_BAFFLE_LOFT_PASS")
			print("GSA_OTA_QUILTED_MATTE_CANVAS_PASS")
			# The slope and contrast of two turned welts are distinct from
			# the existing horizontal baffles and central zip.
			for pocket_side: int in [-1, 1]:
				for row: Vector2i in [Vector2i(62, 15), Vector2i(68, 12), Vector2i(71, 11)]:
					var x := 72 + pocket_side * row.y
					var lip := authored.get_pixel(x, row.x).get_luminance()
					var cavity := authored.get_pixel(x - 2 * pocket_side, row.x).get_luminance()
					var surrounding := authored.get_pixel(x + 2 * pocket_side, row.x).get_luminance()
					if lip - cavity < 0.24 or lip - surrounding < 0.075 or surrounding - cavity < 0.065:
						_fail("Each quilted pocket needs a folded lip, dark opening and unchanged nearby baffle")
						return
			print("GSA_OTA_QUILTED_POCKET_WELTS_PASS 2")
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
