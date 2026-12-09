extends RefCounted
## Original opaque vehicle atlas: cabin backdrop, a stamped hub face,
## door pressings, and neutral white for untextured bodywork.

enum Pane { FRONT, REAR, SIDE_FRONT, SIDE_REAR }

const ATLAS_SIZE := 128
const CELL_SIZE := 32
# Keep the pressed doors in two unused padded tiles. They neither
# overlap the spinning rim band nor disturb the glass or white sample.
const PANEL_START := Vector2(72, 68)
const PANEL_SIZE := Vector2(52, 24)
const PANEL_ROW := 32.0
# The parked work van inherits the vacant glass and uses the otherwise
# unaddressed sedan door tile. Keep the moving and wagon atlases unchanged.
const PARKED_CARGO_TILE := Rect2i(72, 100, 52, 24)
const PARKED_CARGO_DETAIL_MIPS := 4
const HOOD_START := Vector2(60, 68)
const HOOD_SIZE := Vector2(12, 56)
const DOOR_SPAN := Vector2(-0.88, 0.833)
# Center of the protected white gutter between both door tiles. Keep
# room on either side of the coordinate for a bilinear/mipmap footprint.
const SOLID_UV := Vector2(0.75, 0.75)
const NEUTRAL_SWATCH := Rect2i(92, 92, 8, 8)
const RIM_ORIGIN := Vector2(0.25, 0.75)
const RIM_UV_RADIUS := 24.0 / ATLAS_SIZE
const SKY_GLASS := Color("#778580")
const DARK_GLASS := Color("#334447")
const SEAT := Color("#272f2c")
const DRIVER := Color("#303732")
static var _shared_atlas: ImageTexture
static var _front_cabin: ImageTexture
static var _empty_cabin_atlas: ImageTexture
static var _parked_panelvan_atlas: ImageTexture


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
	for style in 2:
		var origin := PANEL_START + Vector2(0, PANEL_ROW * style)
		for y in int(PANEL_SIZE.y):
			for x in int(PANEL_SIZE.x):
				var center := (Vector2(x, y) + Vector2(0.5, 0.5)) / PANEL_SIZE
				paint.set_pixel(int(origin.x) + x, int(origin.y) + y, _door_pressing(center, style == 0))
	for y in int(HOOD_SIZE.y):
		for x in int(HOOD_SIZE.x):
			var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / HOOD_SIZE
			var end_fade := smoothstep(0.05, 0.19, point.x) * (1.0 - smoothstep(0.77, 0.90, point.x))
			var crease := 1.0 - smoothstep(0.024, 0.069, absf(point.y - 0.43))
			var shade := 1.0 - 0.28 * crease * end_fade
			paint.set_pixel(int(HOOD_START.x) + x, int(HOOD_START.y) + y, Color(shade, shade, shade))
	paint.fill_rect(NEUTRAL_SWATCH, Color.WHITE)
	paint.generate_mipmaps()
	_shared_atlas = ImageTexture.create_from_image(paint)
	return _shared_atlas


static func empty_cabin_atlas() -> ImageTexture:
	if _empty_cabin_atlas == null:
		# Parked traffic cabins show low headrests instead of a driver in
		# the windscreen and forward side panes. Keep the original wheel art,
		# paint grooves, rear glass and baked sky in this shared copy.
		var paint := atlas().get_image().duplicate() as Image
		paint.clear_mipmaps()
		for pane: Pane in [Pane.FRONT, Pane.SIDE_FRONT]:
			var left := pane * CELL_SIZE
			for y in CELL_SIZE:
				for x in CELL_SIZE:
					var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / CELL_SIZE
					paint.set_pixel(left + x, y, _color(pane, point, false, true))
			for y in range(CELL_SIZE, CELL_SIZE * 2):
				paint.blit_rect(paint, Rect2i(left, CELL_SIZE - 1, CELL_SIZE, 1), Vector2i(left, y))
		paint.generate_mipmaps()
		_empty_cabin_atlas = ImageTexture.create_from_image(paint)
	return _empty_cabin_atlas


static func parked_panelvan_atlas() -> ImageTexture:
	if _parked_panelvan_atlas == null:
		var old := empty_cabin_atlas().get_image()
		var paint := old.duplicate() as Image
		paint.clear_mipmaps()
		var tile := PARKED_CARGO_TILE
		for y in tile.size.y:
			for x in tile.size.x:
				var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(tile.size)
				paint.set_pixel(tile.position.x + x, tile.position.y + y, _parked_cargo_press(point))
		paint.generate_mipmaps()
		var original := old.get_data()
		var pressed := paint.get_data()
		# Copy only whole texels inside the tile. At coarse mips the tile
		# loses its padding; preserve those original filtered pixels.
		for level in PARKED_CARGO_DETAIL_MIPS:
			var step := 1 << level
			var width := ATLAS_SIZE >> level
			var first := (Vector2(tile.position) / step).ceil()
			var end := (Vector2(tile.end) / step).floor()
			var offset := old.get_mipmap_offset(level)
			for row in range(int(first.y), int(end.y)):
				for channel in range(int(first.x) * 3, int(end.x) * 3):
					var addr := offset + row * width * 3 + channel
					original[addr] = pressed[addr]
		_parked_panelvan_atlas = ImageTexture.create_from_image(Image.create_from_data(
			ATLAS_SIZE, ATLAS_SIZE, true, Image.FORMAT_RGB8, original))
	return _parked_panelvan_atlas


static func parked_cargo_texcoord(point: Vector2) -> Vector2:
	var tile := PARKED_CARGO_TILE
	return (Vector2(tile.position) + Vector2.ONE * 1.5 + point * (Vector2(tile.size) - Vector2.ONE * 3.0)) / ATLAS_SIZE


static func _parked_cargo_press(point: Vector2) -> Color:
	# Rounded steel fillet fades into the original paint. The upper
	# edge reads in shade but the lower part stays lighter than glass.
	var box := (point - Vector2(0.52, 0.45)).abs() - Vector2(0.35, 0.24)
	var edge := box.max(Vector2.ZERO).length() + minf(maxf(box.x, box.y), 0.0) - 0.045
	var well := 1.0 - smoothstep(-0.040, 0.008, edge)
	var bevel := 1.0 - smoothstep(0.006, 0.052, absf(edge))
	var down := smoothstep(0.29, 0.67, point.y)
	var tone := 1.0 - well * lerpf(0.20, 0.065, down) - bevel * lerpf(0.22, 0.0, down)
	return Color(tone, tone, tone)


static func front_cabin() -> ImageTexture:
	if _front_cabin == null:
		# Keep a separately mipmapped tile: filtering cannot mix the
		# moving cabin treatment into a parked pane or a neighboring tile.
		var paint := Image.create_empty(CELL_SIZE, CELL_SIZE, false, Image.FORMAT_RGB8)
		for y in CELL_SIZE:
			for x in CELL_SIZE:
				var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / CELL_SIZE
				paint.set_pixel(x, y, _color(Pane.FRONT, point, true))
		paint.generate_mipmaps()
		_front_cabin = ImageTexture.create_from_image(paint)
	return _front_cabin


static func texcoord(pane: Pane, corner: Vector2, mirror: bool = false) -> Vector2:
	var inset := 2.0
	var x := 1.0 - corner.x if mirror else corner.x
	return (Vector2(pane * CELL_SIZE, 0.0) + Vector2.ONE * inset +
		Vector2(x, corner.y) * (CELL_SIZE - 2.0 * inset)) / ATLAS_SIZE


static func hood_texcoord(z: float, half_width: float) -> Vector2:
	var uv := Vector2(clampf(inverse_lerp(-1.93, -1.08, z), 0.0, 1.0), half_width)
	return (HOOD_START + Vector2.ONE * 1.5 + uv * (HOOD_SIZE - Vector2.ONE * 3.0)) / ATLAS_SIZE


static func is_hood_texcoord(uv: Vector2) -> bool:
	var point := uv * ATLAS_SIZE
	return point.x > HOOD_START.x + 1.0 and point.x < HOOD_START.x + HOOD_SIZE.x - 1.0 \
		and point.y > HOOD_START.y + 1.0 and point.y < HOOD_START.y + HOOD_SIZE.y - 1.0


static func door_texcoord(point: Vector3, hatch: bool) -> Vector2:
	var local := Vector2(inverse_lerp(DOOR_SPAN.x, DOOR_SPAN.y, point.z),
		inverse_lerp(0.277, -0.275, point.y)).clamp(Vector2.ZERO, Vector2.ONE)
	var origin := PANEL_START + Vector2(0, 0 if hatch else PANEL_ROW)
	return (origin + Vector2.ONE + local * (PANEL_SIZE - Vector2.ONE * 2.0)) / ATLAS_SIZE


static func door_tile(uv: Vector2) -> int:
	var pixel := uv * ATLAS_SIZE
	if pixel.x < PANEL_START.x or pixel.x >= PANEL_START.x + PANEL_SIZE.x:
		return -1
	for style in 2:
		var y := PANEL_START.y + style * PANEL_ROW
		if y <= pixel.y and pixel.y < y + PANEL_SIZE.y:
			return style
	return -1


static func _door_pressing(point: Vector2, hatch: bool) -> Color:
	# The hatch has one long side door; the notchback has front and rear
	# doors. Soft baked grooves leave the bonnet, wings and sills untouched.
	var front := Vector2(0.08, 0.025)
	var front_sill := Vector2(0.12, 0.88)
	var rear := Vector2(0.89 if hatch else 0.96, 0.025)
	var rear_sill := Vector2(0.85 if hatch else 0.91, 0.88)
	var seam := maxf(_door_line(point, front, front_sill),
		maxf(_door_line(point, rear, rear_sill), _door_line(point, front_sill, rear_sill)))
	var grip := _door_grip(point, 0.805 if hatch else 0.875)
	if not hatch:
		var split := _door_line(point, Vector2(0.50, 0.025), Vector2(0.53, 0.88))
		seam = maxf(seam, split)
		grip = maxf(grip, _door_grip(point, 0.425))
	var feather := smoothstep(0.0, 0.065, point.x) * (1.0 - smoothstep(0.954, 1.0, point.x))
	var shade := 1.0 - feather * maxf(seam * 0.32, grip * 0.49)
	return Color(shade, shade, shade)


static func _door_line(point: Vector2, a: Vector2, b: Vector2) -> float:
	var nearest := Geometry2D.get_closest_point_to_segment(point, a, b)
	var separation := (point - nearest) * Vector2(1.0, 0.55)
	return 1.0 - smoothstep(0.009, 0.022, separation.length())


static func _door_grip(point: Vector2, center: float) -> float:
	var at := (point - Vector2(center, 0.195)) / Vector2(0.047, 0.062)
	return 1.0 - smoothstep(0.62, 1.12, at.length())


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


static func _color(pane: Pane, point: Vector2, layered_front := false, empty_seats := false) -> Color:
	# One subdued baked reflection and indistinct interior shapes; neither is
	# tied to the weather, camera pose, or in-game passengers.
	var forward_glass := pane in [Pane.FRONT, Pane.REAR]
	var sky := 1.0 - smoothstep(0.17, 0.82, point.y + 0.08 * (point.x - 0.5))
	var glass := DARK_GLASS.lerp(SKY_GLASS, sky * (0.77 if forward_glass else 0.56))
	# A soft roof-of-sky band gives the top of each pane a read at walking
	# distance, but leaves the lower cabin dark. Keep it baked, not mirrored.
	var stride := absf(point.y - (0.22 + (0.14 if forward_glass else 0.07) * point.x))
	glass = glass.lerp(Color("#a3a497"), 0.18 * (1.0 - smoothstep(0.025, 0.16, stride)))
	if pane == Pane.FRONT and not layered_front:
		var dash := smoothstep(0.79, 0.98, point.y + 0.09 * pow(absf(point.x - 0.5) * 2.0, 2.0))
		glass = glass.lerp(Color("#4d4c42"), 0.42 * dash)
	var shapes := 0.0
	var driver := 0.0
	match pane:
		Pane.FRONT:
			shapes = _oval(point, Vector2(0.71, 0.83), Vector2(0.14, 0.21))
			if empty_seats:
				shapes = maxf(shapes, _oval(point, Vector2(0.35, 0.83), Vector2(0.14, 0.21)))
			else:
				driver = maxf(_oval(point, Vector2(0.35, 0.55), Vector2(0.093, 0.14)),
					_oval(point, Vector2(0.36, 0.88), Vector2(0.17, 0.24)))
		Pane.REAR:
			shapes = maxf(_oval(point, Vector2(0.26, 0.81), Vector2(0.116, 0.18)),
				_oval(point, Vector2(0.74, 0.81), Vector2(0.116, 0.18)))
		Pane.SIDE_FRONT:
			if empty_seats:
				shapes = _oval(point, Vector2(0.66, 0.83), Vector2(0.12, 0.18))
			else:
				driver = maxf(_oval(point, Vector2(0.63, 0.56), Vector2(0.13, 0.16)),
					_oval(point, Vector2(0.66, 0.89), Vector2(0.17, 0.20)))
		Pane.SIDE_REAR:
			shapes = _oval(point, Vector2(0.63, 0.83), Vector2(0.12, 0.19))
	var cabin := glass.lerp(SEAT, shapes * 0.67).lerp(DRIVER, driver * 0.71)
	return _front_dash(point, cabin) if layered_front else cabin


static func _front_dash(point: Vector2, cabin: Color) -> Color:
	# The wheel sits behind the dash lip, while the flatter top reflects
	# a little daylight. Keep both low in the glass: the upper sky and
	# the driver's existing head shape continue to show through.
	var rim := ((point - Vector2(0.35, 0.841)) / Vector2(0.145, 0.201)).length()
	var profile := 1.0 - smoothstep(0.08, 0.32, absf(rim - 1.0))
	var wheel := profile * (1.0 - smoothstep(0.790, 0.862, point.y))
	cabin = cabin.lerp(Color("#172220"), 0.91 * wheel)
	var cross := absf(2.0 * point.x - 1.0)
	var binnacle := 1.0 - smoothstep(0.125, 0.211, absf(point.x - 0.35))
	var dash_edge := 0.830 - 0.047 * cross * cross - 0.062 * binnacle
	var deck := smoothstep(dash_edge - 0.020, dash_edge + 0.025, point.y)
	var drop := smoothstep(dash_edge + 0.062, dash_edge + 0.133, point.y)
	var paint := Color("#797767").lerp(Color("#293630"), drop)
	return cabin.lerp(paint, 0.83 * deck)


static func _oval(point: Vector2, center: Vector2, radius: Vector2) -> float:
	return 1.0 - smoothstep(0.68, 1.03, ((point - center) / radius).length())
