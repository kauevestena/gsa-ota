extends RefCounted
## Original opaque vehicle atlas: cabin backdrop, a stamped hub face, and
## neutral white for the remaining vertex-painted bodywork.

enum Pane { FRONT, REAR, SIDE_FRONT, SIDE_REAR }

const ATLAS_SIZE := 128
const CELL_SIZE := 32
const SOLID_UV := Vector2(0.5, 0.75)
const RIM_ORIGIN := Vector2(0.25, 0.75)
const RIM_UV_RADIUS := 24.0 / ATLAS_SIZE
const SKY_GLASS := Color("#778580")
const DARK_GLASS := Color("#334447")
const SEAT := Color("#272f2c")
const DRIVER := Color("#303732")
static var _shared_atlas: ImageTexture


static func atlas() -> ImageTexture:
	if _shared_atlas != null:
		return _shared_atlas
	var paint := Image.create_empty(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGB8)
	paint.fill(Color.WHITE)
	for pane in 4:
		for y in CELL_SIZE:
			for x in CELL_SIZE:
				var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / CELL_SIZE
				paint.set_pixel(pane * CELL_SIZE + x, y, _color(pane, point))
	# Extend the final row into the unused band to keep white out of pane mipmaps.
	paint.blit_rect(paint, Rect2i(0, CELL_SIZE - 1, ATLAS_SIZE, 1), Vector2i(0, CELL_SIZE))
	for y in range(CELL_SIZE + 1, CELL_SIZE * 2):
		paint.blit_rect(paint, Rect2i(0, CELL_SIZE, ATLAS_SIZE, 1), Vector2i(0, y))
	for y in range(68, 124):
		for x in range(4, 60):
			var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / ATLAS_SIZE
			paint.set_pixel(x, y, _stamp((point - RIM_ORIGIN) / RIM_UV_RADIUS))
	paint.generate_mipmaps()
	_shared_atlas = ImageTexture.create_from_image(paint)
	return _shared_atlas


static func texcoord(pane: Pane, corner: Vector2, mirror: bool = false) -> Vector2:
	var inset := 2.0
	var x := 1.0 - corner.x if mirror else corner.x
	return (Vector2(pane * CELL_SIZE, 0.0) + Vector2.ONE * inset +
		Vector2(x, corner.y) * (CELL_SIZE - 2.0 * inset)) / ATLAS_SIZE


static func _stamp(point: Vector2) -> Color:
	# Three stamped pockets keep the main pulse below the 20 FPS sampling
	# limit at route speed. One broad pocket breaks the repeating pattern;
	# the center and lip stay visually steady.
	var radius := point.length()
	var shade := 0.92 - 0.21 * smoothstep(0.81, 1.0, radius)
	for index in 3:
		var vent := point.rotated(TAU * float(index) / 3.0) - Vector2(0, 0.60)
		var pocket := Vector2(0.33, 0.16) if index == 0 else Vector2(0.215, 0.13)
		var contrast := 0.73 if index == 0 else 0.64
		shade -= contrast * (1.0 - smoothstep(0.60, 1.10, (vent / pocket).length()))
	shade -= 0.40 * (1.0 - smoothstep(0.047, 0.075, point.distance_to(Vector2(0, 0.865))))
	shade += 0.08 * (1.0 - smoothstep(0.14, 0.35, radius))
	return Color(shade, shade, shade)


static func _color(pane: Pane, point: Vector2) -> Color:
	# One subdued baked reflection and indistinct interior shapes; neither is
	# tied to the weather, camera pose, or in-game passengers.
	var forward_glass := pane in [Pane.FRONT, Pane.REAR]
	var sky := 1.0 - smoothstep(0.17, 0.82, point.y + 0.08 * (point.x - 0.5))
	var glass := DARK_GLASS.lerp(SKY_GLASS, sky * (0.77 if forward_glass else 0.56))
	# A soft roof-of-sky band gives the top of each pane a read at walking
	# distance, but leaves the lower cabin dark. Keep it baked, not mirrored.
	var stride := absf(point.y - (0.22 + (0.14 if forward_glass else 0.07) * point.x))
	glass = glass.lerp(Color("#a3a497"), 0.18 * (1.0 - smoothstep(0.025, 0.16, stride)))
	if pane == Pane.FRONT:
		var dash := smoothstep(0.79, 0.98, point.y + 0.09 * pow(absf(point.x - 0.5) * 2.0, 2.0))
		glass = glass.lerp(Color("#4d4c42"), 0.42 * dash)
	var shapes := 0.0
	var driver := 0.0
	match pane:
		Pane.FRONT:
			shapes = _oval(point, Vector2(0.71, 0.83), Vector2(0.14, 0.21))
			driver = maxf(_oval(point, Vector2(0.35, 0.55), Vector2(0.093, 0.14)),
				_oval(point, Vector2(0.36, 0.88), Vector2(0.17, 0.24)))
		Pane.REAR:
			shapes = maxf(_oval(point, Vector2(0.26, 0.81), Vector2(0.116, 0.18)),
				_oval(point, Vector2(0.74, 0.81), Vector2(0.116, 0.18)))
		Pane.SIDE_FRONT:
			driver = maxf(_oval(point, Vector2(0.63, 0.56), Vector2(0.13, 0.16)),
				_oval(point, Vector2(0.66, 0.89), Vector2(0.17, 0.20)))
		Pane.SIDE_REAR:
			shapes = _oval(point, Vector2(0.63, 0.83), Vector2(0.12, 0.19))
	return glass.lerp(SEAT, shapes * 0.67).lerp(DRIVER, driver * 0.71)


static func _oval(point: Vector2, center: Vector2, radius: Vector2) -> float:
	return 1.0 - smoothstep(0.68, 1.03, ((point - center) / radius).length())
