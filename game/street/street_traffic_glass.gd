extends RefCounted
## An original low-resolution painted cabin backdrop, shared by the ambient
## cars. Keep it opaque: no glass sort pass or background character meshes.

enum Pane { FRONT, REAR, SIDE_FRONT, SIDE_REAR }

const ATLAS_SIZE := 128
const CELL_SIZE := 32
const SOLID_UV := Vector2(0.5, 0.75)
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
	paint.generate_mipmaps()
	_shared_atlas = ImageTexture.create_from_image(paint)
	return _shared_atlas


static func texcoord(pane: Pane, corner: Vector2, mirror: bool = false) -> Vector2:
	var inset := 2.0
	var x := 1.0 - corner.x if mirror else corner.x
	return (Vector2(pane * CELL_SIZE, 0.0) + Vector2.ONE * inset +
		Vector2(x, corner.y) * (CELL_SIZE - 2.0 * inset)) / ATLAS_SIZE


static func _color(pane: Pane, point: Vector2) -> Color:
	# One subdued baked reflection and indistinct interior shapes; neither is
	# tied to the weather, camera pose, or in-game passengers.
	var sky := 1.0 - smoothstep(0.09, 0.78, point.y + 0.08 * (point.x - 0.5))
	var glass := DARK_GLASS.lerp(SKY_GLASS, sky * (0.49 if pane in [Pane.FRONT, Pane.REAR] else 0.36))
	var stride := absf(point.y - (0.24 + 0.11 * point.x))
	glass = glass.lightened(0.06 * (1.0 - smoothstep(0.0, 0.15, stride)))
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
