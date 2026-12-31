extends RefCounted
## Original single-surface footwear; dimensions in ankle-local metres.

const LABELS := ["field boot", "work shoe", "loafer", "dock boot", "runner", "street shoe"]
# Width, sole thickness, collar height, toe/heel contrast.
const CUTS := [
	Vector4(0.065, 0.026, 0.067, 0.03), Vector4(0.062, 0.022, 0.043, 0.08),
	Vector4(0.055, 0.013, 0.025, 0.12), Vector4(0.070, 0.029, 0.060, 0.06),
	Vector4(0.064, 0.023, 0.031, 0.32), Vector4(0.060, 0.019, 0.037, 0.22)]
const PANELS := ["#4a4433", "#3d4440", "#493c32", "#524333", "#495660", "#4f4940"]
const SOLES := ["#35332c", "#383c35", "#312b27", "#39342b", "#969486", "#777366"]
const SEGMENTS := 12


# Retain only immutable CPU arrays; each character still owns each ArrayMesh.
const SAMPLE_LIMIT := 16
static var _samples: Dictionary = {}
const STREET_SOLE_HEIGHT := 0.068
const SAMPLE_BANK_PATH := "res://street/footwear_samples.zst"
const SAMPLE_BANK_RAW_SIZE := 136664
const SAMPLE_BANK_PACKED_SIZE := 28114
const SAMPLE_BANK_SHA256 := "d0ca20225fd5f53a5500861c5e8b3974909b51861cffe48ca54c170bc2cc7546"
static var _sample_bank_checked := false
static var _sample_bank: Array = []


static func mesh(style: int, side: float, sole_height: float) -> ArrayMesh:
	var key := [style, side, sole_height]
	if not _samples.has(key):
		if _samples.size() >= SAMPLE_LIMIT:
			_samples.erase(_samples.keys()[0])
		var baked := _take_baked_arrays(style, side, sole_height)
		_samples[key] = _build_arrays(style, side, sole_height) if baked.is_empty() else baked
	var shoe := ArrayMesh.new()
	shoe.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _samples[key])
	return shoe

static func _take_baked_arrays(style: int, side: float, sole_height: float) -> Array:
	if sole_height != STREET_SOLE_HEIGHT or (side != -1.0 and side != 1.0) or style < 0 or style >= CUTS.size():
		return []
	if not _sample_bank_checked:
		_sample_bank_checked = true
		_sample_bank = _read_bank()
	if _sample_bank.is_empty():
		return []
	var slot := style * 2 + int(side == 1.0)
	var samples: Array = _sample_bank[slot]
	_sample_bank[slot] = []
	return samples


static func _read_bank() -> Array:
	var file := FileAccess.open(SAMPLE_BANK_PATH, FileAccess.READ)
	if file == null or file.get_length() != SAMPLE_BANK_PACKED_SIZE:
		return []
	var packed := file.get_buffer(SAMPLE_BANK_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != SAMPLE_BANK_SHA256:
		return []
	var raw := packed.decompress(SAMPLE_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != SAMPLE_BANK_RAW_SIZE:
		return []
	var packet: Variant = bytes_to_var(raw)
	if not (packet is Array and packet.size() == CUTS.size() * 2):
		return []
	for item: Variant in packet:
		if not (item is Array and item.size() == Mesh.ARRAY_MAX and item[Mesh.ARRAY_VERTEX] is PackedVector3Array
				and item[Mesh.ARRAY_NORMAL] is PackedVector3Array and item[Mesh.ARRAY_COLOR] is PackedColorArray
				and item[Mesh.ARRAY_INDEX] is PackedInt32Array):
			return []
		var count: int = item[Mesh.ARRAY_VERTEX].size()
		if (count == 0 or item[Mesh.ARRAY_NORMAL].size() != count or item[Mesh.ARRAY_COLOR].size() != count
				or item[Mesh.ARRAY_INDEX].size() != (8 * 6 + 2 * 3) * SEGMENTS):
			return []
	return packet


static func _build_arrays(style: int, side: float, sole_height: float, runner_panels := true, loafer_finish := true, dock_finish := true, work_shoe_finish := true, street_shoe_finish := true) -> Array:
	var cut: Vector4 = CUTS[style]
	var body := Color(PANELS[style])
	var sole := Color(SOLES[style])
	var rubber := -sole_height + cut.y
	# A bevel into the outsole, a shallow rounded toe box, then a much
	# shorter upper behind it. All silhouettes keep their heel and toe contacts.
	var rings: Array[Vector4] = [
		Vector4(-sole_height, cut.x * 0.91, 0.126, -0.057),
		Vector4(-sole_height + 0.007, cut.x, 0.124, -0.057),
		Vector4(rubber - 0.003, cut.x, 0.123, -0.056),
		Vector4(rubber, cut.x * 0.94, 0.119, -0.054),
		Vector4(-0.024, cut.x * 0.88, 0.106, -0.050),
		Vector4(-0.006, cut.x * 0.83, 0.080, -0.032),
		Vector4(0.013, maxf(0.047, cut.x * 0.78), 0.061, -0.013),
		Vector4(cut.z - 0.007, maxf(0.046, cut.x * 0.73), 0.055, -0.006),
		Vector4(cut.z, maxf(0.043, cut.x * 0.68), 0.051, -0.005)]
	var colors: Array[Color] = [sole.darkened(0.28), sole.darkened(0.13), sole, sole.lightened(0.13),
		body.darkened(0.04), body.lightened(0.12), body, body.darkened(0.12), body.darkened(0.22)]
	var form := SurfaceTool.new()
	form.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Neighbouring triangles share local samples. Keep the stock corner order,
	# including the separate 2π sample, so vertex indexing stays identical.
	var positions: Array[PackedVector3Array] = []
	var tangents: Array[PackedVector3Array] = []
	var tints: Array[PackedColorArray] = []
	for ring in rings.size():
		var point_row := PackedVector3Array()
		var tangent_row := PackedVector3Array()
		var tint_row := PackedColorArray()
		for v in SEGMENTS + 1:
			var angle := TAU * v / SEGMENTS
			var point := _section(rings[ring], angle, side)
			point_row.append(point)
			tangent_row.append(_section(rings[ring], angle + 0.001, side) - point)
			var tint := colors[ring]
			if ring == 4 or ring == 5:
				tint = tint.lerp(sole, cut.w * maxf(0.0, -sin(angle)))
			if style == 0:
				# A dark rubber rand wraps the field boot's existing toe and
				# heel. Keep the leather muted and the contact geometry intact.
				var toe := smoothstep(0.10, 0.86, -sin(angle))
				var heel := smoothstep(0.20, 0.89, sin(angle))
				if ring == 4:
					tint = tint.lerp(Color("#2e3028"), maxf(toe * 0.79, heel * 0.73))
				elif ring == 5:
					tint = tint.lerp(Color("#655347"), maxf(toe * 0.82, heel * 0.65))
				elif ring == 6:
					tint = tint.lerp(Color("#6a5847"), 0.66 + 0.10 * toe)
			if style == 1 and work_shoe_finish and ring >= 4 and ring <= 6:
				# Older resident's practical work shoes: dark stitched toe cap,
				# softly worn vamp and darker heel counter, not a uniform boot.
				var toe := smoothstep(0.13, 0.88, -sin(angle))
				var heel := smoothstep(0.18, 0.92, sin(angle))
				var flank := smoothstep(0.27, 0.90, absf(cos(angle)))
				if ring == 4:
					tint = tint.lerp(Color("#292e29"), maxf(toe * 0.86, heel * 0.75))
				elif ring == 5:
					tint = tint.lerp(Color("#656c59"), flank * 0.78 + toe * 0.20).lerp(Color("#343932"), heel * 0.77)
				else:
					tint = tint.lerp(Color("#3b4139"), toe * 0.78).lerp(Color("#737866"), flank * 0.56)
			if style == 2 and loafer_finish and ring >= 4 and ring <= 6:
				# The commuter wears soft leather loafers, not scaled-down boots.
				# Darken the stitched apron and heel, roll a warm leather highlight
				# over the vamp, then tuck it under the saddle at the instep.
				# This is only the existing upper's pigment; all sole contacts stay.
				var front := smoothstep(0.08, 0.93, -sin(angle))
				var heel := smoothstep(0.15, 0.94, sin(angle))
				var side_panel := smoothstep(0.38, 0.94, absf(cos(angle)))
				if ring == 4:
					tint = tint.lerp(Color("#302a25"), maxf(front * 0.70, heel * 0.65))
				elif ring == 5:
					tint = tint.lerp(Color("#80654c"), front * 0.79 + side_panel * 0.13).lerp(Color("#3b3028"), heel * 0.78)
				else:
					tint = tint.lerp(Color("#362c25"), front * 0.83).lerp(Color("#66523e"), side_panel * 0.54)
			if style == 3 and dock_finish and ring >= 4 and ring <= 6:
				# Heavy dock work boot: a charcoal molded toe/heel cap,
				# rubbed leather quarters and a dark flex break at the vamp.
				# No new surface, contact, sole, ankle or stride change.
				var toe := smoothstep(0.10, 0.90, -sin(angle))
				var heel := smoothstep(0.15, 0.92, sin(angle))
				var flank := smoothstep(0.27, 0.92, absf(cos(angle)))
				if ring == 4:
					tint = tint.lerp(Color("#292b28"), maxf(toe * 0.90, heel * 0.84))
				elif ring == 5:
					tint = tint.lerp(Color("#877056"), flank * 0.78).lerp(Color("#35332d"), maxf(toe * 0.85, heel * 0.85))
				else:
					tint = tint.lerp(Color("#77634e"), flank * 0.66).lerp(Color("#39332c"), toe * 0.83)
			if style == 4 and runner_panels and ring >= 4 and ring <= 6:
				# Low-top trainer: a rubber toe bumper, woven side quarters
				# and darker heel counter. The sole and contact positions
				# stay exact; this is color on the existing upper.
				var toe := smoothstep(0.25, 0.88, -sin(angle))
				var heel := smoothstep(0.30, 0.92, sin(angle))
				var flank := smoothstep(0.40, 0.94, absf(cos(angle)))
				if ring == 4:
					tint = tint.lerp(Color("#35434b"), maxf(toe * 0.83, heel * 0.76))
				elif ring == 5:
					tint = tint.lerp(Color("#738891"), flank * 0.72).lerp(Color("#3e4b52"), heel * 0.82)
				else:
					tint = tint.lerp(Color("#657780"), flank * 0.55).lerp(Color("#36424b"), heel * 0.78)
			if style == 5 and street_shoe_finish and ring >= 4 and ring <= 6:
				# Quilted resident's muted suede street shoes. A dark rubber
				# toe bumper and heel counter break up the plain upper, with
				# a warm worn flank and a darker instep under the trouser.
				var toe := smoothstep(0.12,0.88,-sin(angle))
				var heel := smoothstep(0.16,0.94,sin(angle))
				var flank := smoothstep(0.25,0.91,absf(cos(angle)))
				if ring == 4:
					tint = tint.lerp(Color("#383a32"),maxf(toe*0.86,heel*0.79))
				elif ring == 5:
					tint = tint.lerp(Color("#867a65"),flank*0.78+toe*0.12).lerp(Color("#514b3e"),heel*0.81)
				else:
					tint = tint.lerp(Color("#4a4439"),toe*0.72).lerp(Color("#726b5b"),flank*0.59)

			tint_row.append(tint)
		positions.append(point_row)
		tangents.append(tangent_row)
		tints.append(tint_row)
	var corners := [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1),
		Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]
	for row in rings.size() - 1:
		for v in SEGMENTS:
			for corner: Vector2i in corners:
				var ring := row + corner.x
				var sector := v + corner.y
				var incline := positions[row + 1][sector] - positions[row][sector]
				form.set_normal(incline.cross(tangents[ring][sector]).normalized())
				form.set_color(tints[ring][sector])
				form.add_vertex(positions[ring][sector])
	for ring in [0, rings.size() - 1]:
		var normal := Vector3.DOWN if ring == 0 else Vector3.UP
		for v in SEGMENTS:
			var points := [Vector3(0.0, rings[ring].x, rings[ring].w),
				positions[ring][v], positions[ring][v + 1]]
			if ring == 0:
				points.reverse()
			for point in points:
				form.set_normal(normal)
				form.set_color(colors[ring])
				form.add_vertex(point)
	form.index()
	return form.commit_to_arrays()


static func _section(ring: Vector4, angle: float, side: float) -> Vector3:
	var front := -sin(angle)
	var width := ring.y * (1.0 + front * 0.16)
	# A subtly straighter outer edge and hollowed inner midfoot.
	var toe_line := side * maxf(front, 0.0) * 0.12 * ring.y * cos(angle) * cos(angle)
	return Vector3(cos(angle) * width + toe_line, ring.x, ring.w + sin(angle) * ring.z)
