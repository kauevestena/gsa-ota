extends RefCounted

const Wardrobe = preload("res://street/street_wardrobe.gd")


static func _paint_trousers(base: Color, look: int, surveyor: bool, short_skin: Color, chino_folds := true, slack_folds := true, track_short_folds := true, denim_knee_folds := true) -> Image:
	var shorts := not surveyor and look == 3 and short_skin.a > 0.0
	var img := Image.create(64, 80, false, Image.FORMAT_RGB8)
	var shade := base.darkened(0.32)
	var crease := base.lightened(0.13)
	var front := PackedFloat64Array()
	for x in 64:
		front.append(maxf(0.0, 1.0 - absf(float(x) - 48.0) / 17.0))
	var fade_strength := 0.14 if look == 0 and not surveyor else 0.07
	# Outside the knee the color only depends on the original grain index.
	var flat_tones := PackedColorArray()
	for value in 17:
		var grain := (float(value) - 8.0) / 420.0
		flat_tones.append(base.lightened(0.0 + maxf(grain, 0.0)).darkened(maxf(-grain, 0.0)))
	# The grain index repeats after 17 texels along either axis. Copy
	# the same RGB8 colors, then repaint only the knee and field folds.
	var grain_tile := Image.create_empty(17, 17, false, Image.FORMAT_RGB8)
	for y in 17:
		for x in 17:
			var value := (x * 17 + y * 23 + x * y * 3) % 17
			grain_tile.set_pixel(x, y, flat_tones[value])
	for y in range(0, 80, 17):
		for x in range(0, 64, 17):
			img.blit_rect(grain_tile, Rect2i(0, 0, mini(17, 64 - x), mini(17, 80 - y)), Vector2i(x, y))
	# Outside columns 32–63 the knee factor is zero. The shorts pass
	# replaces every texel from row 38 down, including the usual folds.
	var last_row := 74 if surveyor else (38 if shorts else 57)
	for y in range(28, last_row):
		var knee := maxf(0.0, 1.0 - absf(float(y) - 42.0) / 15.0)
		var field_row := surveyor and y >= 43
		for x in range(0 if field_row else 32, 64):
			var fade := knee * front[x] * fade_strength
			var field_fold := field_row and absi(x % 32 - 16) < 13
			if fade == 0.0 and not field_fold:
				continue
			var value := (x * 17 + y * 23 + x * y * 3) % 17
			var cloth := flat_tones[value]
			if fade > 0.0:
				var grain := (float(value) - 8.0) / 420.0
				cloth = base.lightened(fade + maxf(grain, 0.0)).darkened(maxf(-grain, 0.0))
			if field_fold:
				cloth = _field_cloth_fold(cloth, x, y)
			img.set_pixel(x, y, cloth)
	_block(img, 0, 74, 64, 1, shade)
	_block(img, 0, 75, 64, 2, crease)
	_block(img, 31, 13, 2, 63, shade)
	_block(img, 0, 15, 1, 60, shade)
	_block(img, 63, 15, 1, 60, shade)
	for y in range(18, 75, 4):
		_block(img, 2, y, 1, 2, crease)
	if surveyor:
		# The gusset turns around the leg, so the pocket still reads from
		# the ordinary rear walking camera. Fold the lower corners into
		# a stitched edge rather than painting two floating rectangles.
		for y in range(22, 42):
			var hem := maxi(0, y - 38)
			var width := 13 - hem
			for dx in range(-width, width):
				var x := posmod(dx, 64)
				var bevel := dx == -width or dx == width - 1
				var value := img.get_pixel(x, y).lerp(base.darkened(0.20), 0.64)
				if bevel or y >= 40:
					value = value.lerp(shade, 0.75)
				elif y < 25 and not (y == 22 and absi(dx) > 9):
					value = base.lightened(0.38 if y == 23 else 0.14)
				elif y == 26:
					value = value.lerp(shade, 0.66)
				img.set_pixel(x, y, value)
	else:
		match look:
			0:
				_pocket(img, 9, 10, 14, 15, shade, crease)
				_block(img, 13, 21, 7, 1, crease)
				_worn_denim_break(img)
				if denim_knee_folds:
					_denim_knee_gathers(img)
			1:
				_block(img, 47, 18, 1, 54, crease)
				_block(img, 48, 20, 1, 52, shade)
				if slack_folds:
					_slack_knee_and_break(img)
			2:
				_pocket(img, 49, 25, 11, 15, shade, base.lightened(0.21))
				_dock_knee_fold(img)
			3:
				for x in [0, 61]:
					_block(img, x, 15, 3, 59, base.lerp(Color("#a2a79a"), 0.69))
			4:
				for n in 7:
					_block(img, 43 + n, 10 + n, 2, 1, shade)
				_block(img, 12, 13, 13, 2, crease)
				if chino_folds:
					_chino_knee_break(img)
	if shorts:
		if track_short_folds:
			_track_short_gathers(img)
		_track_short_fill(img, base, short_skin)
	img.generate_mipmaps()
	return img


static func _worn_denim_break(img: Image) -> void:
	# A broad compression fold just above the old work jeans' cuff.
	# High on the outer shin, low on the inner shin, tapering before
	# the seam. This is pigment only; the leg silhouette does not change.
	for y in range(50, 72):
		for x in range(5, 60):
			var front_panel := x >= 32
			var cross := float(x - (48 if front_panel else 16))
			var spread := 1.0 - smoothstep(6.0, 13.0, absf(cross))
			if spread < 0.001:
				continue
			var fold := (62.5 if front_panel else 59.0) + cross * (0.26 if front_panel else -0.27)
			var depth := float(y) - fold
			var ridge := 1.0 - smoothstep(0.65, 4.3, absf(depth + 2.8))
			var under := 1.0 - smoothstep(0.40, 3.4, absf(depth - 1.1))
			var grain := img.get_pixel(x, y)
			img.set_pixel(x, y, grain.lightened(ridge * spread * 0.16).darkened(under * spread * 0.25))


# Faded ridges across the old denim knee and compressed creases behind
# it. Leave pockets, seams and the separately authored lower-cuff break.
static func _denim_knee_gathers(img: Image) -> void:
	for y in range(29, 50):
		for x in range(5, 59):
			if x in [31, 32]:
				continue
			var rear := x < 32
			var across := float(x - (16 if rear else 48))
			var span := 1.0 - smoothstep(6.0, 12.0, absf(across))
			var fold := (39.0 if rear else 44.0) + across * (0.29 if rear else -0.18) + cos(across * 0.24)
			var depth := float(y) - fold
			var ridge := 1.0 - smoothstep(0.45, 3.5, absf(depth + 2.7))
			var hollow := 1.0 - smoothstep(0.35, 3.2, absf(depth - 1.0))
			var echo := 1.0 - smoothstep(0.4, 2.9, absf(depth + 7.2))
			var cloth := img.get_pixel(x,y)
			img.set_pixel(x,y,cloth.lightened(span * (0.17 * ridge + (0.07 if rear else 0.10) * echo))
				.darkened(span * (0.22 if rear else 0.15) * hollow))


static func _dock_knee_fold(img: Image) -> void:
	# The heavy canvas gathers over the knee rather than ending at a
	# dark, straight stripe. Leave the pocket and side seams authored.
	for y in range(41, 59):
		for x in range(35, 61):
			var across := float(x - 48)
			var falloff := 1.0 - smoothstep(4.0, 13.0, absf(across))
			var fold := 47.0 + absf(across) * 0.19
			var height := float(y) - fold
			var ridge := 1.0 - smoothstep(0.35, 3.8, absf(height + 2.1))
			var crease := 1.0 - smoothstep(0.28, 2.8, absf(height - 1.0))
			var cloth := img.get_pixel(x, y)
			img.set_pixel(x, y, cloth.lightened(ridge * falloff * 0.12).darkened(crease * falloff * 0.18))


# Soft, irregular cloth folds on both faces of the straight chinos.
# The drape is broad enough to read at walking distance, but all pocket
# edges, hems and side seams retain their original colors.
static func _slack_knee_and_break(img: Image) -> void:
	# A pressed trouser drapes from the knee and gathers just above the
	# shoe. The straight center line and stitched side seams stay intact.
	for x in range(5, 60):
		if x in [31, 32, 47, 48]:
			continue
		var rear := x < 32
		var across := float(x - (16 if rear else 48))
		var edge := 1.0 - smoothstep(8.0, 13.0, absf(across))
		for y in range(35, 72):
			var knee := (42.0 if rear else 48.0) + across * (0.26 if rear else -0.23)
			var ankle := (61.0 if rear else 67.0) - across * 0.20
			var knee_fold := 1.0 - smoothstep(0.6, 3.8, absf(y - knee))
			var knee_ridge := 1.0 - smoothstep(0.5, 3.3, absf(y - knee + 4.0))
			var shoe_fold := 1.0 - smoothstep(0.6, 3.4, absf(y - ankle))
			var shoe_ridge := 1.0 - smoothstep(0.4, 3.0, absf(y - ankle + 3.5))
			var tone := img.get_pixel(x,y)
			img.set_pixel(x,y,tone.lightened(edge * (0.12 * knee_ridge + 0.105 * shoe_ridge))
				.darkened(edge * ((0.18 if rear else 0.13) * knee_fold + 0.16 * shoe_fold)))


static func _chino_knee_break(img: Image) -> void:
	for x in range(5, 60):
		var rear := x < 32
		var cross := float(x - (16 if rear else 48))
		var span := 1.0 - smoothstep(7.0, 13.0, absf(cross))
		if span <= 0.0:
			continue
		for y in range(29, 70):
			# A bent leg pinches the cloth behind the knee and redirects
			# the front crease down past the knee rather than across it.
			var knee := (42.0 if rear else 49.0) + cross * (0.28 if rear else -0.27) + 1.2 * cos(cross * 0.23)
			var crease := 1.0 - smoothstep(0.5, 3.8, absf(y - knee))
			var ridge := 1.0 - smoothstep(0.45, 3.4, absf(y - knee + 4.1))
			var echo := 1.0 - smoothstep(0.45, 3.6, absf(y - knee - 7.8))
			var lower_fade := smoothstep(49.0, 60.0, y) * (1.0 - smoothstep(65.0, 70.0, y))
			var crease_shift := 0.08 if rear else 0.13
			var fabric := img.get_pixel(x, y)
			img.set_pixel(x, y, fabric.lightened(span * (0.13 * ridge + crease_shift * lower_fade * (1.0 - smoothstep(1.0, 7.0, absf(cross)))))
				.darkened(span * ((0.23 if rear else 0.19) * crease + 0.085 * echo)))


# Nylon creases fan from the moving thigh and gather just above the
# sewn hem. Leave the stripes, side seams, skin, sock and hem unchanged.
static func _track_short_gathers(img: Image) -> void:
	for y in range(18, 38):
		for x in range(5, 59):
			if x in [31, 32]:
				continue
			var back := x < 32
			var cross := float(x - (16 if back else 48))
			var span := 1.0 - smoothstep(5.0, 12.0, absf(cross))
			var fold := (31.0 if back else 29.0) + cross * (0.21 if back else -0.27)
			var depth := float(y) - fold
			var crown := 1.0 - smoothstep(0.5, 3.1, absf(depth + 2.2))
			var hollow := 1.0 - smoothstep(0.5, 3.1, absf(depth - 1.1))
			var hem := smoothstep(32.0, 34.0, y) * (1.0 - smoothstep(35.0, 38.0, y))
			var cloth := img.get_pixel(x, y)
			img.set_pixel(x, y, cloth.lightened(span * (0.16 * crown + 0.08 * hem))
				.darkened(span * 0.22 * hollow))


static func _track_short_fill(img: Image, base: Color, skin: Color) -> void:
	var hem := base.darkened(0.26)
	var turned := base.lightened(0.10)
	var sock := Color("#b2ad96")
	var binding := Color("#4b6263")
	for y in range(38, 80):
		for x in 64:
			var field := float((x * 19 + y * 31 + x * y * 7) % 15) / 620.0
			var tone := skin.darkened(field)
			if y < 41:
				tone = turned if y == 38 else hem
			elif y >= 65:
				tone = sock.lightened(0.035 if (x % 4) < 2 else 0.0)
				if y <= 66 or (y >= 69 and y <= 70):
					tone = binding.lightened(0.04 if (x % 4) < 2 else 0.0)
				elif y >= 76:
					tone = tone.darkened(0.12)
			img.set_pixel(x, y, tone)


static func _field_cloth_fold(cloth: Color, x: int, y: int) -> Color:
	# Wide, feathered cloth breaks survive the street camera. Keep the
	# rolled cuffs, outseams and raised cargo pockets in their own ink.
	var rear := x < 32
	var cross := float(x - (16 if rear else 48))
	var panel := 1.0 - smoothstep(6.0, 13.0, absf(cross))
	var fold := 50.5 + cross * (0.25 if rear else -0.24)
	var trough := (1.0 - smoothstep(0.8, 3.7, absf(float(y) - fold))) * panel
	var lip := (1.0 - smoothstep(0.7, 4.0, absf(float(y) - fold + 4.0))) * panel
	var shin := smoothstep(54.0, 62.0, y) * (1.0 - smoothstep(66.0, 73.0, y)) * panel
	var worn := cloth.lightened((0.105 if rear else 0.085) * lip + 0.075 * shin)
	return worn.darkened((0.23 if rear else 0.18) * trough)


static func _paint_track_sleeve(base: Color) -> Image:
	# One low-resolution swatch for both sleeves. U=0 wraps around the
	# outside seam, leaving one muted piping strip visible front or back.
	var img := Image.create_empty(64, 96, false, Image.FORMAT_RGB8)
	var piping := base.lerp(Color("#b8bea4"), 0.83)
	var tones := PackedColorArray()
	tones.resize(13)
	for y in 96:
		if y >= 90:
			img.fill_rect(Rect2i(0, y, 64, 1), base.darkened(0.18 if y % 2 == 0 else 0.12))
			continue
		var wash := 0.032 * sin(PI * y / 96.0)
		var taper := smoothstep(7.0, 16.0, y) * (1.0 - smoothstep(87.0, 90.0, y))
		for value in 13:
			var grain := (float(value) - 6.0) / 520.0
			tones[value] = base.lightened(wash + maxf(0.0, grain)).darkened(maxf(0.0, -grain))
		for x in 64:
			var edge := mini(x, 63 - x)
			var value := (x * 13 + y * 17 + x * y * 3) % 13
			var tone := tones[value]
			if edge >= 3 and edge <= 6:
				tone = tone.lerp(piping.darkened(0.13 if edge == 3 or edge == 6 else 0.0), taper)
			img.set_pixel(x, y, tone)
	img.generate_mipmaps()
	return img


static func _paint_dock_sleeve(base: Color) -> Image:
	var ink := Wardrobe._dock_yoke_tone(base)
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGB8)
	for y in 48:
		var faded := 0.06 * smoothstep(9.0, 33.0, y)
		var shade := 0.13 if y >= 43 else 0.0
		for x in 48:
			var thread := float((x * 29 + y * 11 + x * y) % 17 - 8) / 520.0
			img.set_pixel(x, y, ink.lightened(faded + maxf(thread, 0.0)).darkened(shade + maxf(-thread, 0.0)))
	img.generate_mipmaps()
	return img


static func _paint_coat_sleeve(base: Color) -> Image:
	# A soft canvas fade over the outer bend leaves the jacket cloth
	# distinct from the hand. At the end is a doubled, turned canvas edge.
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGB8)
	var fold := base.lerp(Color("#ad9077"), 0.62)
	for y in 48:
		var wear := smoothstep(11.0, 22.0, y) * (1.0 - smoothstep(31.0, 39.0, y))
		for x in 48:
			var seam := mini(x, 47 - x)
			var yarn := float((x * 13 + y * 17 + x * y) % 13 - 6) * 0.002
			var tone := base.lerp(fold, wear * (1.0 - smoothstep(7.0, 20.0, seam)) * 0.49)
			if seam < 2:
				tone = tone.darkened(0.105 * (1.0 - smoothstep(36.0, 42.0, y)))
			if y == 43 or y == 47:
				tone = base.darkened(0.22)
			elif y >= 44:
				tone = fold
			img.set_pixel(x, y, tone.lightened(maxf(yarn, 0.0)).darkened(maxf(-yarn, 0.0)))
	img.generate_mipmaps()
	return img


static func _paint_torso(base: Color, look: int, surveyor: bool, soft_straps := true, folded_waist := true, track_pocket_loft := true, coat_blade_folds := true, dock_rear_drape := true, dock_pocket_loft := true, soft_field_binding := true, field_pocket_folds := true, track_back_drape := true, commuter_shell_folds := true, field_side_drape := true) -> Image:
	var img := _torso_grain_image(base)
	var shade := base.darkened(0.24)
	var thread := base.lightened(0.16)
	_block(img, 0, 88, 96, 2, shade)
	_block(img, 0, 90, 96, 5, base.darkened(0.12))
	match look:
		0:
			if surveyor:
				_block(img, 71, 14, 2, 74, shade)
				_pocket(img, 61, 42, 8, 15, shade, thread)
				_pocket(img, 76, 42, 8, 15, shade, thread)
			else:
				_work_jacket(img, base, shade, thread, coat_blade_folds)
		1:
			_commuter_shell(img, base)
			if commuter_shell_folds:
				_commuter_chest_gathers(img)
			# Keep the bag and its fabric shadow above the jacket finish.
			for y in range(23, 85):
				_block(img, 64 + floori((y - 23) * 0.26), y, 4, 1, Color("#463a31"))
				_block(img, 32 - floori((y - 23) * 0.26), y, 4, 1, Color("#463a31"))
		2:
			# The two slate raglan panels reach the sleeve-side seam.
			# The clay chest and back stay distinct at walking-camera distance.
			var yoke := Wardrobe._dock_yoke_tone(base)
			for x in 96:
				var side := minf(float(posmod(x, 48)), float(posmod(-x, 48)))
				var seam := roundi(lerpf(47.0, 12.0, smoothstep(0.0, 18.0, side)))
				for y in range(seam):
					var weight := smoothstep(0.0, 2.0, float(seam - y))
					var yarn := float((x * 17 + y * 31 + x * y) % 13) / 430.0
					img.set_pixel(x, y, img.get_pixel(x, y).lerp(yoke.lightened(yarn), weight))
				_block(img, x, seam, 1, 1, base.darkened(0.20))
			_dock_work_apron(img, soft_straps, dock_rear_drape, dock_pocket_loft)
			var underlayer := base.lerp(Color("#c1b9a5"), 0.72)
			for x in 96:
				# Leave the loose undershirt's original visible hem.
				var edge := 91 + roundi(2.0 * absf(sin(TAU * x / 96.0)))
				_block(img, x, edge - 1, 1, 1, shade)
				_block(img, x, edge, 1, 96 - edge, underlayer)
		3:
			_track_jacket(img, base, track_pocket_loft, track_back_drape)
		4:
			_bound_quilt(img, base)
	if surveyor:
		_field_canvas(img, base, folded_waist, soft_field_binding, field_pocket_folds)
		if field_side_drape:
			_field_side_drape(img)
	img.generate_mipmaps()
	return img


# A working vest bends from the armholes toward the lower rear tab.
# Confine the soft alternating creases to plain side canvas; no pocket,
# binding, shoulder tape, lower waist treatment, or front texel moves.
static func _field_side_drape(img: Image) -> void:
	for side: int in [-1, 1]:
		for y in range(46, 63):
			var vertical := smoothstep(46.0, 49.0, y) * (1.0 - smoothstep(57.0, 63.0, y))
			var crease := 10.7 + 0.14 * (y - 44.0)
			if side == 1:
				crease = 36.6 - 0.12 * (y - 44.0)
			for x in (range(6, 14) if side < 0 else range(34, 42)):
				var edge := smoothstep(6.0, 9.0, x) * (1.0 - smoothstep(12.0, 14.0, x)) if side < 0 else smoothstep(34.0, 36.0, x) * (1.0 - smoothstep(39.0, 42.0, x))
				var soft := vertical * edge
				var groove := 1.0 - smoothstep(0.35, 1.8, absf(x - crease))
				var ridge := 1.0 - smoothstep(0.3, 1.5, absf(x - crease + side * 2.0))
				img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.21 * groove * soft).lightened(0.09 * ridge * soft))


static func _dock_work_apron(img: Image, soft_straps: bool, rear_drape: bool, pocket_loft: bool) -> void:
	var canvas := Color("#424950")
	var thread := canvas.lightened(0.18)
	var bib_canvas := Color("#806d53")
	var seam := canvas.darkened(0.24)
	for y in range(9, 96):
		# Two narrower woven ties cross between the shoulder blades and
		# fasten at the apron, rather than forming one flat painted X.
		var tie_run := clampf((y - 9.0) / 46.0, 0.0, 1.0)
		var left_tie := lerpf(-14.0, 9.0, tie_run) + sin(PI * tie_run) * 1.4
		var right_tie := lerpf(14.0, -9.0, tie_run) + sin(PI * tie_run) * 0.4
		for x in 96:
			var front := absf(float(x)-72.0)
			var back := float(x)-24.0
			var waist := 65 - roundi(3.0 * absf(cos(TAU * float(x) / 48.0)))
			var bib_top := 31.0 + 4.0 * smoothstep(6.0, 15.0, front)
			var bib_width := lerpf(13.0, 20.0, smoothstep(32.0, 63.0, y))
			var face := y >= bib_top and front <= bib_width
			var rear := y >= 48 and absf(back) <= lerpf(7.0, 23.0, smoothstep(48.0, 63.0, y))
			var strap_distance := front - lerpf(13.0, 8.0, smoothstep(9.0, 32.0, y))
			var fore_strap := 0.0
			if y <= 34:
				fore_strap = 1.0 - smoothstep(1.7, 3.3, absf(strap_distance)) if soft_straps \
					else float(absf(strap_distance) <= 2.7)
			if y >= waist or face or rear or fore_strap > 0.0:
				var yarn := float((x * 13 + y * 29 + x * y) % 19 - 9) / 510.0
				var tone := canvas.lightened(maxf(0.0, yarn)).darkened(maxf(0.0, -yarn))
				# The front is sewn as a lighter doubled work panel.
				# Fade at the side seams without changing the original ties or hem.
				if face:
					var edge := (1.0 - smoothstep(14.0, 23.0, front)) * lerpf(1.0, 0.83, smoothstep(69.0, 95.0, y))
					var pull := float(y) - (37.0 + 0.65 * (float(x) - 64.0))
					var worn := 0.23 * smoothstep(33.0, 44.0, y) * (1.0 - smoothstep(58.0, 72.0, y))
					worn *= 1.0 - smoothstep(0.5, 5.5, absf(pull))
					tone = tone.lerp(bib_canvas.lightened(worn), edge * 0.96)
					var bound_edge := minf(float(y) - bib_top, bib_width - front)
					tone = tone.darkened(0.20 * (1.0 - smoothstep(0.1, 1.7, bound_edge)))
				# The tight ties pull the same canvas diagonally toward each hip.
				# Keep the bib and pocket dark, and soften the troughs before the hem.
				if y >= 62 and front < 24.0:
					var lateral := front / 24.0
					var drag := lerpf(78.0, 64.0, lateral * lateral)
					var strength := smoothstep(62.0, 69.0, y) * (1.0 - smoothstep(85.0, 92.0, y))
					strength *= 1.0 - smoothstep(17.0, 24.0, front)
					var raised := (1.0 - smoothstep(0.0, 5.5, absf(y - (drag - 2.5)))) * strength
					var tucked := (1.0 - smoothstep(0.0, 5.0, absf(y - (drag + 4.0)))) * strength
					tone = tone.lightened(0.108 * raised).darkened(0.21 * tucked)
				# Weight of the rear work apron hangs from the side ties:
				# two shallow diagonal folds only below the webbing and
				# above the separate undershirt hem. Preserve seams.
				if rear_drape and rear and y >= 64 and y < 87 and absf(back) < 19.0:
					var drape := smoothstep(64.0, 69.0, y) * (1.0 - smoothstep(80.0, 87.0, y))
					drape *= 1.0 - smoothstep(13.0, 19.0, absf(back))
					var diagonal := 75.5 - 0.33 * back + 1.4 * sin(back * 0.16)
					var raise := (1.0 - smoothstep(0.0, 5.5, absf(y - (diagonal - 3.4)))) * drape
					var hollow := (1.0 - smoothstep(0.0, 5.0, absf(y - (diagonal + 3.0)))) * drape
					tone = tone.lightened(0.145 * raise).darkened(0.225 * hollow)
				if soft_straps and fore_strap > 0.0 and not face and not rear and y < waist:
					# Blend the two webbing shoulders into the tee instead of
					# a full texel stair step. The binding and bib stay put.
					var warp := smoothstep(0.0, 1.0, absf(strap_distance + 0.5))
					tone = img.get_pixel(x, y).lerp(tone.lightened(0.10 * (1.0 - warp)), fore_strap)
				img.set_pixel(x, y, tone)
			if y < 55:
				var under := img.get_pixel(x, y)
				for tie in [Vector2(right_tie, 0.05), Vector2(left_tie, 0.22)]:
					var distance: float = back - tie.x
					var opacity := 1.0 - smoothstep(1.55, 2.55, absf(distance))
					if opacity <= 0.0:
						continue
					var web := canvas.lightened(tie.y + 0.095 * (1.0 - absf(distance + 0.35) / 3.0))
					under = under.lerp(web, opacity)
				img.set_pixel(x, y, under)
	_block(img, 62, 31, 4, 3, thread)
	_block(img, 78, 31, 4, 3, thread)
	# Broad sewn pocket with a soft lower corner, not an outlined print.
	for y in range(43, 56):
		for x in range(65, 79):
			var side := absf(float(x) - 71.5)
			var edge := side + smoothstep(51.0, 55.0, y) * 1.8
			var coverage := 1.0 - smoothstep(5.5, 7.0, edge)
			var pocket := bib_canvas.darkened(0.30 + 0.12 * smoothstep(47.0, 56.0, y))
			if y <= 44:
				pocket = pocket.lightened(0.16)
			elif edge > 5.7:
				pocket = pocket.darkened(0.14)
			# Loaded canvas bows forward under the opening, then gathers
			# into the existing rounded lower seam. Preserve lip and stitch.
			if pocket_loft and y >= 45 and y <= 53 and edge < 5.2:
				var softness := (1.0 - smoothstep(3.5, 5.2, edge)) * smoothstep(44.0, 46.5, y) * (1.0 - smoothstep(52.0, 54.0, y))
				var ridge := 47.5 + 1.8 * pow(side / 5.2, 2.0)
				var raised := 1.0 - smoothstep(0.25, 2.2, absf(float(y) - ridge))
				var tucked := 1.0 - smoothstep(0.25, 2.0, absf(float(y) - (ridge + 3.0)))
				pocket = pocket.lightened(0.22 * raised * softness).darkened(0.19 * tucked * softness)
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(pocket, coverage))
	_block(img, 71, 56, 2, 9, seam)


static func _torso_grain_image(base: Color) -> Image:
	var img := Image.create(96, 96, false, Image.FORMAT_RGB8)
	# Each row's grain index has a period of 19 columns. Convert its RGB
	# samples once in an exact format strip, then blit those same bytes.
	var strip := Image.create(19, 96, false, Image.FORMAT_RGB8)
	# Grain has only 19 possible values. Evaluate each original blend once
	# per row, then pick the same color for each authored pixel.
	var tones := PackedColorArray()
	tones.resize(19)
	for y in 96:
		var fade := 0.044 * sin(PI * y / 96.0)
		for value in 19:
			var grain := (float(value) - 9.0) / 350.0
			tones[value] = base.lightened(fade + maxf(0.0, grain)).darkened(maxf(0.0, -grain))
		for x in 19:
			var value := (x * 29 + y * 37 + x * y * 7) % 19
			strip.set_pixel(x, y, tones[value])
	for x in range(0, 96, 19):
		img.blit_rect(strip, Rect2i(0, 0, mini(19, 96 - x), 96), Vector2i(x, 0))
	return img


static func _bound_quilt(img: Image, shirt: Color) -> void:
	# The armholes and neck expose the same knit as the sleeves. Keep the
	# puffed bands and seams aligned with the existing skinned torso rings.
	# Muted tobacco canvas against the lighter knit, with the same zipper
	# and baffle relief. Keep the two layers distinct without glossy trim.
	var vest := shirt.lerp(Color("#ad5d46"), 0.83)
	var piping := vest.darkened(0.35)
	# Seam and base tones share the same thirteen grain weights.
	var base_tones := [vest, vest.darkened(0.21)]
	var yarn_tones := PackedColorArray()
	yarn_tones.resize(2 * 13)
	for tint in base_tones.size():
		for value in 13:
			var grain := float(value - 6) / 400.0
			yarn_tones[tint * 13 + value] = base_tones[tint].lightened(maxf(grain, 0.0)).darkened(maxf(-grain, 0.0))
	# Let the mesh provide the brighter sunlight. Roll a muted canvas
	# value over the padding so the panel still reads in shade without
	# turning into glossy painted stripes when it crosses into sun.
	var loft_tones := PackedColorArray()
	loft_tones.resize(13 * 13)
	for step in 13:
		var raised := vest.darkened(0.12).lerp(vest.lightened(0.145), float(step) / 12.0)
		for value in 13:
			var grain := float(value - 6) / 400.0
			loft_tones[step * 13 + value] = raised.lightened(maxf(grain, 0.0)).darkened(maxf(-grain, 0.0))
	var sides := PackedFloat64Array()
	var centers := PackedFloat64Array()
	sides.resize(96)
	centers.resize(96)
	for x in 96:
		sides[x] = minf(float(posmod(x, 48)), float(posmod(-x, 48)))
		centers[x] = absf(x - (72.0 if x >= 48 else 24.0))
	for y in range(2, 89):
		var armhole := 0.75 + 11.0 * (1.0 - smoothstep(7.0, 46.0, y))
		var neck := 10.0 * (1.0 - smoothstep(4.0, 27.0, y))
		var rear_neck := neck * (1.0 - smoothstep(2.0, 13.0, y))
		var hem := minf(float(y) - 3.0, 86.0 - y)
		var tint := 0
		for seam: float in Wardrobe.QUILT_BAFFLES:
			if absf(seam - y) <= 1.0:
				tint = 1
				break
		var loft := -1.0
		if tint == 0:
			for band in Wardrobe.QUILT_BAFFLES.size() - 1:
				var low: float = Wardrobe.QUILT_BAFFLES[band + 1]
				var high: float = Wardrobe.QUILT_BAFFLES[band]
				if y > low and y < high:
					var rise := (y - low) / (high - low)
					loft = smoothstep(0.02, 0.32, rise) * (1.0 - smoothstep(0.37, 0.90, rise))
					break
		for x in 96:
			var edge := minf(sides[x] - armhole, hem)
			var neck_depth := neck if x >= 48 else rear_neck
			if neck_depth > 0.0:
				edge = minf(edge, centers[x] - neck_depth)
			if edge < -1.0:
				continue
			if edge < 1.0:
				img.set_pixel(x, y, piping)
				continue
			var grain := (x * 13 + y * 17 + x * y) % 13
			if loft >= 0.0:
				var roundness := 1.0 - 0.36 * smoothstep(7.0, 22.0, centers[x])
				var step := clampi(roundi(12.0 * loft * roundness), 0, 12)
				img.set_pixel(x, y, loft_tones[step * 13 + grain])
			else:
				img.set_pixel(x, y, yarn_tones[tint * 13 + grain])
	# Slanted fabric welts on the two handwarmer pockets. Keep them
	# inside the padded lower front: the bright edge is folded canvas,
	# not a zipper or a separate pocket mesh.
	for side: int in [-1, 1]:
		for y in range(59, 76):
			var distance := float(y - 59) / 16.0
			var x := 72 + side * roundi(16.0 - 7.0 * distance)
			var taper := smoothstep(0.0, 0.17, distance) * (1.0 - smoothstep(0.82, 1.0, distance))
			for inset in 4:
				var px := x - side * inset
				var color := img.get_pixel(px, y)
				var tone := vest.darkened(0.43) if inset > 0 else vest.lightened(0.28)
				img.set_pixel(px, y, color.lerp(tone, taper * (0.83 if inset in [0, 2] else 0.62)))
	# The front zip ends at the bound hem, leaving the knit visible below.
	_block(img, 70, 24, 5, 61, piping)
	_block(img, 72, 25, 1, 58, vest.lightened(0.18))
	_block(img, 72, 23, 2, 4, Color("#ad9d80"))


static func _field_canvas(img: Image, shirt: Color, folded_waist: bool, soft_binding: bool, pocket_folds: bool) -> void:
	# Read as two garments even when the torso is only a few dozen pixels
	# tall. Paint the hem, side cutouts and open neck into the existing map.
	# A dusty sand outer layer stays lighter than the sage work shirt
	# in shade; the contrast is carried by the whole vest, not the tape.
	var canvas := Color("#9b947d")
	var binding := Color("#514e3d")
	var tape := Color("#b7ab84")
	var stitch := canvas.lightened(0.16)
	var recessed_shirt := shirt.darkened(0.13)
	var sides := PackedFloat64Array()
	var hems := PackedFloat64Array()
	sides.resize(96)
	hems.resize(96)
	for x in 96:
		var side := minf(float(posmod(x, 48)), float(posmod(-x, 48)))
		sides[x] = side
		# End higher over the sides, a little lower over the back.
		hems[x] = 87.0 + 2.0 * smoothstep(6.0, 24.0, side)
	for y in range(6, 91):
		var armhole := 2.0 + 9.0 * (1.0 - smoothstep(15.0, 44.0, y))
		var neck := maxf(0.0, 11.0 * (1.0 - smoothstep(7.0, 35.0, y)))
		var fade := 0.025 * sin(PI * y / 96.0)
		var hem_wear := smoothstep(59.0, 88.0, y) * 0.085
		var cloth := canvas.lerp(Color("#756b57"), hem_wear)
		for x in 96:
			var seam := sides[x] - armhole
			if x >= 56 and x < 88 and y < 35:
				seam = minf(seam, absf(x - 72.0) - neck)
			seam = minf(seam, hems[x] - y)
			var fleck := (float((x * 11 + y * 7 + x * y) % 17) - 8.0) / 390.0
			# Fractional texel coverage only where the curved neckline and
			# arm openings cross the upper atlas. Keep the center of the
			# binding dark, its woven texture and all lower cloth intact.
			if soft_binding and y < 46 and absf(seam) < 1.5:
				var inside := recessed_shirt.lightened(maxf(fleck, 0.0))
				var edge := binding.lightened(0.05 * float((x + y) % 3))
				var fold := 0.065 * (1.0 - smoothstep(4.0, 11.0, seam))
				var outside := cloth.lightened(fade + maxf(fleck, 0.0)).darkened(fold + maxf(-fleck, 0.0))
				var painted := inside if seam < -1.0 else (edge if seam < 1.0 else outside)
				var softened := inside.lerp(edge, smoothstep(-1.5, -0.5, seam))
				softened = softened.lerp(outside, smoothstep(0.5, 1.5, seam))
				img.set_pixel(x, y, painted.lerp(softened, 1.0 - smoothstep(38.0, 46.0, y)))
			elif seam < -1.0:
				img.set_pixel(x, y, recessed_shirt.lightened(maxf(fleck, 0.0)))
			elif seam < 1.0:
				img.set_pixel(x, y, binding.lightened(0.05 * float((x + y) % 3)))
			else:
				var fold := 0.065 * (1.0 - smoothstep(4.0, 11.0, seam))
				img.set_pixel(x, y, cloth.lightened(fade + maxf(fleck, 0.0)).darkened(fold + maxf(-fleck, 0.0)))
	# Thin, asymmetrical pull creases instead of two padded-looking
	# horizontal bands. The fabric is pulled down at the left seam and
	# gathers up at the right waist; the tape and pockets are separate.
	for x in range(6, 43):
		var left := (1.0 - smoothstep(7.0, 23.0, x)) * smoothstep(5.0, 10.0, x)
		var right := smoothstep(24.0, 38.0, x) * (1.0 - smoothstep(38.0, 43.0, x))
		var left_pull := 63.0 + 0.72 * (x - 8.0)
		var right_pull := 77.0 - 0.64 * (x - 24.0)
		for y in range(55, 86):
			var left_dark := 1.0 - smoothstep(0.5, 2.2, absf(y - left_pull))
			var right_dark := 1.0 - smoothstep(0.8, 3.1, absf(y - right_pull))
			var right_echo := 1.0 - smoothstep(0.5, 2.6, absf(y - right_pull - 7.0))
			var lit_edge := 1.0 - smoothstep(0.4, 2.4, absf(y - right_pull + 2.7))
			var fade := (left + right) * smoothstep(58.0, 76.0, y) * (1.0 - smoothstep(79.0, 86.0, y))
			var fabric := img.get_pixel(x, y).lerp(Color("#a39b85"), 0.28 * fade)
			img.set_pixel(x, y, fabric.lightened(0.058 * right * lit_edge)
				.darkened(0.180 * left * left_dark + right * (0.195 * right_dark + 0.072 * right_echo)))
	# Turn the rear waist away from its flat bright swatch. The cloth
	# drapes around the body and gathers along an irregular lower seam.
	# Leave the notebook flap, shoulder bindings, front and outer hem.
	if folded_waist:
		for x in range(7, 42):
			var span := (float(x) - 24.0) / 17.0
			var side := absf(span)
			var inset := 1.0 - smoothstep(0.73, 1.0, side)
			var ridge := 79.0 - 3.0 * span + 1.5 * cos(PI * span)
			var hip_pull := 77.0 - 0.64 * (x - 24.0)
			var pull_weight := smoothstep(24.0, 33.0, x)
			for y in range(60, 87):
				var fabric := img.get_pixel(x, y)
				# The lower bend sits below the side pull; retain both its
				# shaded core and its upper catchlight around the hip.
				var clear_pull := smoothstep(4.5, 8.0, absf(y - hip_pull))
				var lower := smoothstep(68.0, 78.0, y) * (1.0 - smoothstep(82.0, 87.0, y))
				lower *= lerpf(1.0, clear_pull, pull_weight)
				var gather := 1.0 - smoothstep(0.6, 4.6, absf(float(y) - ridge))
				var shoulder := 1.0 - smoothstep(0.25, 2.9, absf(float(y) - ridge + 3.8))
				fabric = fabric.lerp(Color("#777360"), inset * lower * (0.18 + 0.10 * side))
				img.set_pixel(x, y, fabric.darkened(0.115 * inset * gather * lower)
					.lightened(0.022 * inset * shoulder * lower))
	# A narrow grey shoulder yoke and a warm binding arc give the crew
	# vest a recognisable rear collar without a large painted rectangle.
	for x in range(13, 36):
		var span := absf(x - 24.0) / 11.0
		var edge := 17 + roundi(5.0 * (1.0 - span * span))
		for y in range(9, edge):
			var grain := float((x * 23 + y * 41) % 11) / 450.0
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color("#71735b").lightened(grain),
				minf(1.0 - span * 0.32, smoothstep(8.0, 12.0, y))))
		_block(img, x, edge, 1, 2, binding.darkened(0.05))
		_block(img, x, edge + 2, 1, 3, tape.darkened(span * 0.09))
	# A short shoulder binding follows the real vest opening. Below it,
	# the small side tabs are separate from the notebook pocket, so the
	# rear no longer reads like two backpack straps joined at the bottom.
	for x in [15, 31]:
		for y in range(23, 43):
			var end := 1.0 - smoothstep(33.0, 42.0, y)
			for side in 2:
				var px: int = x + side
				img.set_pixel(px, y, img.get_pixel(px, y).lerp(tape.darkened(0.10), 0.91 * end))
	for x in [12, 33]:
		_block(img, x, 63, 3, 3, tape.darkened(0.17))
	for x in [60, 83]:
		_block(img, x, 27, 2, 35, tape)
	# A garment facing around the zip is wider than the seam itself.
	# Narrow it between the pocket edges, then let it fold toward the
	# hem. The worn fastener has a short pull, not a full-length shine.
	for y in range(35, 85):
		var width := 1.6 + 2.0 * smoothstep(51.0, 61.0, y)
		var fold := (1.0 - smoothstep(72.0, 84.0, y)) * 0.20
		for x in range(68, 77):
			var offset := float(x) + 0.5 - (72.0 + fold)
			var mask := 1.0 - smoothstep(width - 0.8, width + 0.6, absf(offset))
			var edge := smoothstep(0.5, 2.9, absf(offset))
			var lining := binding.lerp(canvas, (0.14 if offset > 0.0 else 0.48) + 0.22 * edge)
			var stitch_hue := stitch.lerp(binding, 0.43)
			if absf(offset) < 0.78:
				lining = binding.lerp(stitch_hue, 0.29 if y % 3 == 0 else 0.10)
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(lining, mask))
	_block(img, 71, 38, 2, 4, binding.darkened(0.10))
	_block(img, 72, 38, 1, 3, Color("#b2a585"))
	for pocket: Vector4 in Wardrobe.FIELD_POCKETS:
		if pocket.x == 24.0:
			_field_notebook_pouch(img, pocket, canvas, binding, stitch)
			continue
		_pocket(img, roundi(pocket.x - pocket.y), roundi(pocket.z), roundi(2.0 * pocket.y),
			roundi(pocket.w - pocket.z + 1.0), binding, stitch)
		if pocket_folds:
			_field_tool_pocket_folds(img, pocket, canvas, binding)
	_block(img, 18, 27, 12, 4, Color("#b9b48f"))
	_block(img, 75, 29, 6, 4, Color("#b9b48f"))


# The two front tool pockets are canvas, not flat hard patches. Keep
# the original flap, sewn sides and lower edge and shade only the lining.
static func _field_tool_pocket_folds(img: Image, pocket: Vector4, canvas: Color, binding: Color) -> void:
	var x0 := roundi(pocket.x - pocket.y)
	var width := roundi(2.0 * pocket.y)
	var y0 := roundi(pocket.z)
	var height := roundi(pocket.w - pocket.z + 1.0)
	for y in range(y0 + 3, y0 + height - 1):
		for x in range(x0 + 1, x0 + width - 1):
			var u := (float(x) + 0.5 - pocket.x) / (pocket.y - 1.0)
			var v := float(y - y0)
			var edge := 1.0 - smoothstep(0.72, 1.05, absf(u))
			var fade := smoothstep(2.0, 5.0, v) * (1.0 - smoothstep(13.0, 16.0, v))
			var bend := 6.8 + 2.0 * u * u + (0.75 if pocket.x < 72.0 else -0.75) * u
			var lifted := 1.0 - smoothstep(0.4, 2.8, absf(v - bend))
			var tucked := 1.0 - smoothstep(0.4, 2.5, absf(v - bend - 3.0))
			var tone := img.get_pixel(x, y).lerp(canvas, 0.28 * lifted * edge * fade)
			tone = tone.lerp(binding.darkened(0.12), 0.39 * tucked * edge * fade)
			img.set_pixel(x, y, tone)


static func _field_notebook_pouch(img: Image, pocket: Vector4, canvas: Color, seam: Color, stitch: Color) -> void:
	# Soft rounded canvas, not a flat rectangular patch. Stay over the
	# same sewn-in relief and keep the bottom corners clear of the tape.
	for y in range(35, 53):
		for x in range(14, 34):
			var side := absf(float(x) + 0.5 - pocket.x)
			var down := float(y) + 0.5 - pocket.z
			var corner := Vector2(maxf(0.0, side - 6.4), maxf(0.0, absf(down - 8.6) - 5.2))
			var edge := 1.0 - smoothstep(2.6, 3.7, corner.length())
			if edge <= 0.0:
				continue
			var curved_fold := 3.5 + 1.6 * pow(side / pocket.y, 2)
			var groove := 1.0 - smoothstep(0.5, 1.7, absf(down - curved_fold))
			var lip := 1.0 - smoothstep(0.6, 2.6, absf(down - curved_fold + 1.8))
			var welt := smoothstep(1.4, 3.2, corner.length()) * 0.46
			var fall := smoothstep(7.0, 17.5, down)
			var fleck := float((x * 11 + y * 7 + x * y) % 11 - 5) / 340.0
			var panel := canvas.lerp(seam, 0.37 + 0.23 * groove + 0.12 * fall + welt * 0.24)
			panel = panel.lerp(stitch, lip * 0.46).lightened(maxf(0.0, fleck)).darkened(maxf(0.0, -fleck))
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(panel, edge))


static func _pocket(img: Image, x: int, y: int, w: int, h: int, shade: Color, thread: Color) -> void:
	_block(img, x, y, w, h, shade)
	_block(img, x + 1, y + 2, w - 2, h - 3, shade.lightened(0.16))
	_block(img, x, y, w, 2, thread)


static func _track_jacket(img: Image, base: Color, pocket_loft: bool, back_drape: bool) -> void:
	# Split the aged nylon into shoulder and chest panels. Both chevrons
	# meet at shoulder height on the side seams to avoid a broken band.
	# Large warm panel against deep petrol nylon reads even in street shade.
	var yoke := base.lerp(Color("#b6a383"), 0.91)
	var stripe := base.lerp(Color("#d4c7a7"), 0.90)
	var binding := base.darkened(0.42)
	for x in 96:
		var u := float(x % 48) / 24.0 - 1.0
		var center := 1.0 - absf(u)
		var center_depth := 15.0 if x >= 48 else 10.0
		var edge := 25 + roundi(center_depth * center)
		for y in range(edge):
			# Worn nylon catches broad light above its piping, then
			# rolls back into the seam and down around each side.
			var cross := smoothstep(0.02, 0.86, center)
			var height := float(y) / float(edge)
			var roll := smoothstep(0.16, 0.47, height) * (1.0 - smoothstep(0.64, 0.97, height))
			var form := yoke.lightened(0.055 * roll).darkened(0.095 * (1.0 - cross) + 0.085 * smoothstep(0.76, 1.0, height))
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(form, 0.82))
		_block(img, x, edge, 1, 1, stripe.darkened(0.11))
		_block(img, x, edge + 1, 1, 2, stripe)
		_block(img, x, edge + 3, 1, 1, stripe.darkened(0.23))
		_block(img, x, edge + 4, 1, 1, base.darkened(0.20))
	# Tie the light shoulder panel back into the darker rib-knit collar.
	# The narrow curved binding follows the round opening rather than
	# painting an entire flat colour across the top of the jacket.
	for center in [24, 72]:
		for x in range(center - 16, center + 17):
			var span := absf(float(x - center)) / 16.0
			var edge := 4 + roundi(7.0 * (1.0 - span * span))
			for y in range(edge):
				var feather := 1.0 - smoothstep(float(edge - 2), float(edge + 1), y)
				var shade := (0.73 + 0.035 * float((x + 3 * y) % 4))
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(base.darkened(0.08), feather * shade))
	_block(img, 70, 9, 4, 78, binding)
	_block(img, 72, 13, 1, 73, stripe.darkened(0.12))
	_block(img, 71, 15, 2, 5, Color("#aeaa97"))
	for y in range(64, 77):
		var slope := floori(float(y - 64) * 0.43)
		_block(img, 62 - slope, y, 2, 1, binding)
		_block(img, 80 + slope, y, 2, 1, binding)
		_block(img, 64 - slope, y, 1, 1, base.lightened(0.18))
		_block(img, 79 + slope, y, 1, 1, base.lightened(0.18))
	if pocket_loft:
		# The hand openings are folds in the nylon, not a pair of
		# straight stripes. Keep the openings and shade their soft edges.
		for y in range(61, 81):
			var t := clampf(float(y - 64) / 12.0, 0.0, 1.0)
			var fade := smoothstep(61.0, 67.0, y) * (1.0 - smoothstep(75.0, 80.0, y))
			var opening := 10.5 + 5.0 * t
			for x in range(49, 96):
				# Keep each existing welt and its stitched edge intact.
				var stitch := floori(float(y - 64) * 0.43)
				if y >= 64 and y < 77 and ((x >= 62 - stitch and x <= 64 - stitch)
						or (x >= 79 + stitch and x <= 81 + stitch)):
					continue
				var distance := absf(float(x) + 0.5 - 72.0) - opening
				var lip := smoothstep(-5.8, -3.1, distance) * (1.0 - smoothstep(-2.0, -0.6, distance))
				var inset := smoothstep(-1.3, 0.3, distance) * (1.0 - smoothstep(2.0, 4.2, distance))
				var cloth := img.get_pixel(x, y)
				img.set_pixel(x, y, cloth.lightened(0.12 * lip * fade).darkened(0.26 * inset * fade))

	if back_drape:
		# The rear nylon shell gathers asymmetrically toward the elastic
		# waist. Leave the chevron, outer side seams and hem untouched.
		for x in range(6, 43):
			var side: float = (float(x) - 24.0) / 18.0
			var falloff := smoothstep(0.17, 0.54, absf(side)) * (1.0 - smoothstep(0.72, 1.0, absf(side)))
			var fold := 72.0 - 7.0 * side + 3.0 * cos(PI * side)
			for y in range(49, 86):
				var vertical := smoothstep(49.0, 60.0, y) * (1.0 - smoothstep(79.0, 86.0, y))
				var dark := 1.0 - smoothstep(0.5, 3.3, absf(y - fold))
				var edge := 1.0 - smoothstep(0.6, 3.5, absf(y - fold + 4.1))
				var echo := 1.0 - smoothstep(0.8, 3.6, absf(y - fold - 8.0))
				var cloth := img.get_pixel(x, y)
				img.set_pixel(x, y, cloth.lightened(0.15 * vertical * edge * falloff)
					.darkened(vertical * falloff * (0.29 * dark + 0.13 * echo)))



static func _commuter_shell(img: Image, base: Color) -> void:
	# A half-zipped nylon shell, different from the open work jacket and
	# track top. Its seams and pocket welts are painted on the same cloth.
	var inside := Color("#909184")
	var fold := base.lightened(0.18)
	var facing_fold := base.lightened(0.14)
	var trim := base.darkened(0.38)
	var seam := base.darkened(0.18)
	# Show an actual turned storm collar instead of a uniformly pale bib.
	# The exposed knit narrows quickly into the slider; both folded nylon
	# facings carry a shadow beside the raised seam.
	for y in range(2, 33):
		var opening := maxi(1, roundi(8.0 * (1.0 - smoothstep(4.0, 27.0, float(y)))))
		for x in range(72 - opening, 72 + opening):
			var edge := smoothstep(0.44, 1.0, absf(float(x) + 0.5 - 72.0) / float(opening))
			var rib := 8.5 - 3.7 * pow(absf(float(x - 72)) / 8.0, 1.7)
			var collar := smoothstep(rib - 1.8, rib, float(y)) * (1.0 - smoothstep(rib + 1.2, rib + 3.2, float(y)))
			var knit := inside.lerp(Color("#4f5a53"), maxf(edge * 0.68, maxf(collar * 0.67, smoothstep(13.0, 25.0, float(y)) * 0.71)))
			img.set_pixel(x, y, knit.darkened(0.026 * float(y % 3)))
		var facing := 4 if y < 13 else 2
		_block(img, 72 - opening - facing, y, facing, 1, facing_fold)
		_block(img, 72 + opening, y, facing, 1, facing_fold)
		_block(img, 72 - opening - 1, y, 1, 1, trim)
		_block(img, 72 + opening, y, 1, 1, trim)
	_block(img, 70, 32, 4, 57, trim)
	_block(img, 72, 36, 1, 50, base.lightened(0.24))
	_block(img, 71, 32, 2, 5, Color("#b6ad86"))
	for y in range(58, 74):
		var rise := floori(float(y - 58) * 0.32)
		_block(img, 60 - rise, y, 2, 1, trim)
		_block(img, 82 + rise, y, 2, 1, trim)
		_block(img, 62 - rise, y, 1, 1, fold)
		_block(img, 81 + rise, y, 1, 1, fold)
	# A darker waxed storm panel sits above the curved rear seam.
	# The grain stays in the cloth; the existing hood and strap overlay it.
	for x in range(3, 46):
		var distance := absf(float(x - 24))
		var seam_y := 24 + roundi(4.0 * (1.0 - distance / 19.0))
		var spread := 1.0 - smoothstep(16.0, 23.0, distance)
		for y in range(3, seam_y + 8):
			var grain := img.get_pixel(x, y)
			var wax := grain.lerp(base.darkened(0.44).lerp(Color("#31515a"), 0.28), 0.82)
			var edge := 1.0 - smoothstep(float(seam_y), float(seam_y + 7), float(y))
			img.set_pixel(x, y, grain.lerp(wax, edge * spread * smoothstep(2.0, 8.0, float(y))))
		if x >= 5 and x < 43:
			_block(img, x, seam_y, 1, 2, seam)
			_block(img, x, seam_y - 1, 1, 1, fold)

	# Broad soft hood cloth under the neck; leave the lower yoke seam intact.
	for y in range(3, 24):
		var half := roundi(3.0 + 10.0 * sin(PI * float(y) / 25.0))
		for x in range(24 - half, 25 + half):
			var edge := absf(float(x - 24)) / maxf(1.0, float(half))
			var rim := smoothstep(0.58, 0.91, edge)
			var ridge := (1.0 - smoothstep(0.04, 0.36, edge)) * smoothstep(5.0, 12.0, y)
			var washed := base.lerp(Color("#8aa0a8"), 0.74 * (1.0 - ridge))
			var tone := washed.darkened(0.12 * rim + 0.25 * ridge)
			img.set_pixel(x, y, tone)


	# The dropped rain hem is bound with a wider strip of waxed cloth,
	# fading around the sides rather than circling the front pockets.
	for y in range(84, 96):
		for x in range(3, 46):
			var across := smoothstep(2.0, 12.0, float(x)) * (1.0 - smoothstep(35.0, 45.0, float(x)))
			var depth := smoothstep(83.0, 91.0, float(y))
			var old := img.get_pixel(x, y)
			img.set_pixel(x, y, old.lerp(base.lerp(Color("#7f8a86"), 0.69), across * depth))


# The loose commuter shell compresses diagonally beneath the arms.
# Keep the zipper, pocket welts and overlaid satchel strap as authored.
static func _commuter_chest_gathers(img: Image) -> void:
	for side: float in [-1.0, 1.0]:
		for x in range(52, 93):
			var lateral := (float(x) + 0.5 - 72.0) * side
			if lateral < 3.0 or lateral > 20.0:
				continue
			var spread := smoothstep(3.0, 7.0, lateral) * (1.0 - smoothstep(16.0, 20.0, lateral))
			for y in range(35, 58):
				var row := float(y)
				var fold := 46.0 - 0.39 * (lateral - 8.0) + side * 1.5
				var second := 54.0 - 0.23 * (lateral - 8.0) - side
				var shadow := exp(-pow((row - fold) / 1.7, 2.0)) * 0.21
				shadow += exp(-pow((row - second) / 1.6, 2.0)) * 0.12
				var ridge := exp(-pow((row - fold + 2.0) / 1.5, 2.0)) * 0.14
				ridge += exp(-pow((row - second + 1.8) / 1.5, 2.0)) * 0.08
				var cloth := img.get_pixel(x, y)
				img.set_pixel(x, y, cloth.darkened(shadow * spread).lightened(ridge * spread))


static func _work_jacket(img: Image, base: Color, shade: Color, thread: Color, blade_folds: bool) -> void:
	# Separate the old jacket from its faded undershirt with a wide collar
	# opening that still reads when the whole resident is only 65 px tall.
	var shirt := Color("#899083")
	var facing := base.darkened(0.35)
	var collar := base.lerp(Color("#c1b48c"), 0.44)
	for y in range(3, 52):
		var opening := roundi(lerpf(10.0, 0.0, smoothstep(13.0, 51.0, y)))
		if opening > 0:
			# Leave the exposed tee lighter than the neckline, with a
			# round neck and a separate shadow inside the canvas.
			for x in range(72 - opening, 72 + opening):
				var neck := 10.0 - 4.3 * pow(absf(float(x - 72)) / 10.0, 1.55)
				var rib := smoothstep(neck - 1.5, neck + 1.5, float(y)) * (1.0 - smoothstep(neck + 2.4, neck + 5.0, float(y)))
				var underneath := smoothstep(20.0, 46.0, float(y))
				var edge := smoothstep(0.44, 1.0, absf(float(x) + 0.5 - 72.0) / float(opening))
				var tone := shirt.lerp(Color("#5b6255"), underneath * 0.82)
				tone = tone.lerp(Color("#5e6257"), maxf(rib * 0.76, edge * 0.63))
				img.set_pixel(x, y, tone.darkened(0.024 * float(y % 3)))
		var fold := roundi(lerpf(6.0, 1.0, smoothstep(24.0, 43.0, y)))
		if y >= 11:
			_block(img, 72 - opening - fold, y, fold, 1, collar)
			_block(img, 72 + opening, y, fold, 1, collar)
			_block(img, 71 - opening, y, 1, 1, facing)
			_block(img, 72 + opening, y, 1, 1, facing)
	_block(img, 70, 51, 4, 37, facing)
	for y in [56, 68, 80]:
		_block(img, 71, y, 2, 2, base.lightened(0.31))
	_chore_patch_pocket(img, 58, base, shade, -1.0)
	_chore_patch_pocket(img, 77, base, shade, 1.0)
	# The back is closed cloth, with a shallow shoulder yoke between seams.
	for x in range(5, 43):
		var y := 25 + roundi(4.0 * (1.0 - absf(float(x - 24)) / 19.0))
		var strength := 0.19 * smoothstep(0.0, 6.0, float(mini(x - 5, 43 - x)))
		for row in range(6, y - 1):
			var grain := smoothstep(6.0, 15.0, float(row))
			var cloth := img.get_pixel(x, row).darkened(strength * grain)
			var shoulder_wear := smoothstep(5.0, 12.0, float(row)) * smoothstep(0.0, 9.0, float(mini(x - 5, 43 - x)))
			var canvas := cloth.lerp(Color("#ae8267"), 0.72)
			img.set_pixel(x, row, cloth.lerp(canvas, shoulder_wear * 0.72 * (1.0 - smoothstep(19.0, 24.0, float(row)))))
		_block(img, x, y - 1, 1, 1, thread)
		_block(img, x, y, 1, 1, shade)

	# A closed action pleat falls below the back yoke. It tapers into the
	# cloth at mid-back, rather than reading as an opening at the hem.
	for y in range(30, 72):
		var fade := 1.0 - smoothstep(47.0, 71.0, y)
		var shift := 0.30 * smoothstep(35.0, 69.0, y)
		for x in range(18, 31):
			var distance := float(x - 24) - shift
			var fold := 1.0 - smoothstep(0.55, 2.55, absf(distance))
			var lip := 1.0 - smoothstep(0.55, 1.65, absf(distance + 2.25))
			var grain := img.get_pixel(x, y)
			img.set_pixel(x, y, grain.darkened(0.18 * fold * fade).lightened(0.13 * lip * fade))

	if blade_folds:
		# Canvas bows slightly beside each shoulder blade before falling
		# away at the side seams. Keep the old yoke and center pleat exact.
		for y in range(31, 69):
			var height := smoothstep(30.0, 39.0, y) * (1.0 - smoothstep(52.0, 69.0, y))
			for side: float in [-1.0, 1.0]:
				for x in range(6, 42):
					var across := side * (x + 0.5 - 24.0)
					if across < 7.0 or across >= 17.0:
						continue
					var margin := smoothstep(7.0, 9.0, across) * (1.0 - smoothstep(14.0, 17.0, across))
					var axis := lerpf(13.5, 10.0, smoothstep(33.0, 64.0, y)) + (0.4 if side > 0.0 else 0.0)
					var fold := (1.0 - smoothstep(0.7, 3.8, absf(across - axis))) * margin * height
					var fall := (1.0 - smoothstep(0.3, 3.1, absf(across - (axis + 2.7)))) * margin * height
					var old := img.get_pixel(x, y)
					img.set_pixel(x, y, old.lightened(0.14 * fold).darkened(0.18 * fall))


static func _block(img: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), color)


static func _chore_patch_pocket(img: Image, x: int, canvas: Color,
		seam: Color, side: float) -> void:
	# A turned mouth casts a shadow on cloth, not a bright rectangular
	# badge. Keep each pocket in its sewn bounds and ease the lower corners.
	for row in 13:
		var taper := 1 if row >= 11 else 0
		for col in range(taper, 9 - taper):
			var u := float(col - 4) / 4.0
			var lip_y := 1.15 + side * u * 0.68
			var lip := 1.0 - smoothstep(0.25, 1.40, absf(row - lip_y))
			var opening := 1.0 - smoothstep(0.25, 1.8, absf(row - lip_y - 1.7))
			var edge := smoothstep(0.56, 1.0, absf(u))
			var curve := 1.0 - smoothstep(0.0, 1.0, absf(u + side * 0.15))
			var underlying := img.get_pixel(x + col, 45 + row)
			var fill := underlying.lerp(canvas, 0.28).darkened(0.18 - 0.09 * curve)
			var tone := fill.lerp(seam, maxf(0.6 * edge, 0.74 * opening))
			tone = tone.lerp(canvas.lightened(0.20), lip * (0.64 - 0.35 * edge))
			if row >= 11:
				tone = tone.lerp(seam, 0.40 * float(row - 10))
			img.set_pixel(x + col, 45 + row, tone)



# Olive twill on the surveyor's original rolled sleeve: a narrow turned
# cuff, a tapered rearward elbow fold and a faint longitudinal seam.
static func _paint_field_sleeve(base: Color) -> Image:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGB8)
	for y in 48:
		for x in 48:
			var seam := float(mini(x, 47 - x))
			var grain := float((x * 17 + y * 11 + x * y) % 11 - 5) * 0.002
			var wrap := TAU * float(x) / 48.0
			var fold_center := 30.0 + 3.0 * cos(wrap)
			var across := 1.0 - smoothstep(7.0, 21.0, seam)
			var ridge := (1.0 - smoothstep(1.0, 5.5, absf(float(y) - fold_center))) * across
			var hollow := (1.0 - smoothstep(0.5, 3.0, absf(float(y) - fold_center - 4.5))) * across
			var tone := base.lightened(0.13 * ridge).darkened(0.16 * hollow)
			var sewn := (1.0 - smoothstep(0.0, 2.4, seam)) * (1.0 - smoothstep(36.0, 42.0, y))
			tone = tone.darkened(0.15 * sewn)
			if y == 43 or y == 47:
				tone = base.darkened(0.22)
			elif y >= 44:
				tone = base.lightened(0.14)
			img.set_pixel(x, y, tone.lightened(maxf(grain, 0.0)).darkened(maxf(-grain, 0.0)))
	img.generate_mipmaps()
	return img


# Slate sweater under the quilted vest: rounded knit ribs and a soft
# compressed elbow, with a darker double-knit turned cuff. No cloth geometry.
static func _paint_quilt_sleeve(base: Color) -> Image:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGB8)
	for y in 48:
		for x in 48:
			var angle := TAU * float(x) / 48.0
			var ridge_center := 30.0 + 3.0 * cos(angle)
			var ridge := (1.0 - smoothstep(0.8, 4.4, absf(float(y) - ridge_center))) * (0.62 + 0.38 * cos(angle))
			var trough := (1.0 - smoothstep(0.5, 3.2, absf(float(y) - ridge_center - 4.0))) * (0.62 + 0.38 * cos(angle))
			var ribs := 0.5 + 0.5 * cos(TAU * float(x) / 4.0)
			var thread := float((x * 17 + y * 11 + x * y) % 13 - 6) * 0.002
			var tone := base.lightened(0.088 * ribs + 0.12 * ridge).darkened(0.04 + 0.15 * trough)
			if y >= 42:
				tone = base.darkened(0.24 - 0.13 * ribs)
				if y in [42, 47]:
					tone = tone.darkened(0.11)
			img.set_pixel(x, y, tone.lightened(maxf(thread, 0.0)).darkened(maxf(-thread, 0.0)))
	img.generate_mipmaps()
	return img
