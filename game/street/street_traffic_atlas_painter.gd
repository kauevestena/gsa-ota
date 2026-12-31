extends RefCounted
## Exact fallback atlas authoring; loaded only when baked data is unavailable.
const Glass = preload("res://street/street_traffic_glass.gd")
const Pane = Glass.Pane
const ATLAS_SIZE = Glass.ATLAS_SIZE
const CELL_SIZE = Glass.CELL_SIZE
const PANEL_START = Glass.PANEL_START
const PANEL_SIZE = Glass.PANEL_SIZE
const PANEL_ROW = Glass.PANEL_ROW
const PARKED_CARGO_TILE = Glass.PARKED_CARGO_TILE
const PARKED_FRONT_DETAIL_MIPS = Glass.PARKED_FRONT_DETAIL_MIPS
const PARKED_CARGO_DETAIL_MIPS = Glass.PARKED_CARGO_DETAIL_MIPS
const HOOD_START = Glass.HOOD_START
const HOOD_SIZE = Glass.HOOD_SIZE
const DELIVERY_GASKET = Glass.DELIVERY_GASKET
const NEUTRAL_SWATCH = Glass.NEUTRAL_SWATCH
const RIM_ORIGIN = Glass.RIM_ORIGIN
const RIM_UV_RADIUS = Glass.RIM_UV_RADIUS
const SKY_GLASS = Glass.SKY_GLASS
const DARK_GLASS = Glass.DARK_GLASS
const SEAT = Glass.SEAT
const DRIVER = Glass.DRIVER


static func _legacy_moving_image(driver_volume := true) -> Image:
	var paint := Image.create_empty(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGB8)
	paint.fill(Color.WHITE)
	for pane in 4:
		for y in CELL_SIZE:
			for x in CELL_SIZE:
				var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / CELL_SIZE
				paint.set_pixel(pane * CELL_SIZE + x, y, _color(pane, point, false, false, false, false))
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
	if driver_volume:
		paint = _moving_driver_detail(paint)
	return _with_delivery_gasket(paint)


# The shared atlas also supplies parked derivatives. Preserve its original
# distant mixed levels; only fine front-pane texels acquire driver volume.
static func _moving_driver_detail(legacy: Image) -> Image:
	var detail := legacy.duplicate() as Image
	detail.clear_mipmaps()
	for y in range(14, 25):
		for x in range(8, 15):
			var uv := (Vector2(x,y) + Vector2.ONE * .5) / CELL_SIZE
			detail.set_pixel(x, y, _color(Pane.FRONT, uv, false, false, false, true))
	detail.generate_mipmaps()
	var original := legacy.get_data()
	var painted := detail.get_data()
	for level in 4:
		var offset := legacy.get_mipmap_offset(level)
		var side := ATLAS_SIZE >> level
		var pane_size := CELL_SIZE >> level
		for y in pane_size:
			var start := offset + y * side * 3
			for channel in pane_size * 3:
				original[start + channel] = painted[start + channel]
	return Image.create_from_data(ATLAS_SIZE, ATLAS_SIZE, true, Image.FORMAT_RGB8, original)


static func _with_sedan_sill(legacy: Image) -> Image:
	var painted := legacy.duplicate() as Image
	painted.clear_mipmaps()
	var start := Vector2i(PANEL_START + Vector2(0, PANEL_ROW))
	for y in range(16, 24):
		for x in range(4, 48):
			var u := (float(x)+.5)/PANEL_SIZE.x
			var v := (float(y)+.5)/PANEL_SIZE.y
			var end_fade := smoothstep(.07,.17,u)*(1.0-smoothstep(.84,.94,u))
			var fold := smoothstep(.685,.73,v)*(1.0-smoothstep(.745,.81,v))
			var tint := end_fade * (-.36*smoothstep(.725,.854,v)+.078*fold)
			var point := start+Vector2i(x,y)
			var stock := painted.get_pixelv(point)
			painted.set_pixelv(point, stock.lightened(tint) if tint>=0.0 else stock.darkened(-tint))
	painted.generate_mipmaps()
	# Transfer only the local low sill and two fine mips. The coarsest
	# mixed atlas samples, adjacent tiles and wheels remain the same.
	var pixels := legacy.get_data()
	var detail := painted.get_data()
	for level in 3:
		var step := 1 << level
		var row_stride := (ATLAS_SIZE >> level) * 3
		var first := (start + Vector2i(4,16)) / step
		var after := (start + Vector2i(48,24) + Vector2i.ONE*(step-1)) / step
		var base := legacy.get_mipmap_offset(level)
		for y in range(first.y,after.y):
			var offset := base + y*row_stride + first.x*3
			for n in range((after.x-first.x)*3):
				pixels[offset+n] = detail[offset+n]
	return Image.create_from_data(ATLAS_SIZE,ATLAS_SIZE,true,Image.FORMAT_RGB8,pixels)


# Recessed pull handles on the moving notchback's two doors. Narrow
# upper metal lips sit above a deeper shadow and are not circular vents.
# Copy isolated aligned rectangles at base and two fine mip levels.
static func _with_sedan_grips(legacy: Image) -> Image:
	var painted := legacy.duplicate() as Image
	painted.clear_mipmaps()
	var origin := Vector2i(PANEL_START + Vector2(0, PANEL_ROW))
	var patches := [Rect2i(origin + Vector2i(16, 0), Vector2i(12, 8)),
		Rect2i(origin + Vector2i(40, 0), Vector2i(12, 8))]
	for i in patches.size():
		var patch: Rect2i = patches[i]
		var center := Vector2((0.425 if i == 0 else 0.875) * PANEL_SIZE.x, 0.195 * PANEL_SIZE.y)
		for y in range(patch.position.y, patch.end.y):
			for x in range(patch.position.x, patch.end.x):
				var local := Vector2(x, y) - Vector2(origin) + Vector2.ONE * 0.5
				var point := local / PANEL_SIZE
				# Same seam and feather as the original panel, independently
				# of the previous oval. Keep seams even beside the pocket.
				var seam := maxf(_door_line(point, Vector2(0.08,0.025), Vector2(0.12,0.88)),
					maxf(_door_line(point,Vector2(0.96,0.025),Vector2(0.91,0.88)),
					_door_line(point,Vector2(0.12,0.88),Vector2(0.91,0.88))))
				seam = maxf(seam,_door_line(point,Vector2(0.50,0.025),Vector2(0.53,0.88)))
				var feather := smoothstep(0.0,0.065,point.x)*(1.0-smoothstep(0.954,1.0,point.x))
				var shade := 0.0
				for sy in 4:
					for sx in 4:
						var q := local-center+(Vector2(sx,sy)+Vector2.ONE*0.5)/4.0-Vector2.ONE*0.5
						var edge := (q.abs()-Vector2(2.48,0.80)).max(Vector2.ZERO).length()
						var pocket := 1.0-smoothstep(0.22,0.70,edge)
						var bar := (1.0-smoothstep(2.1,2.8,absf(q.x)))*(1.0-smoothstep(0.26,0.64,absf(q.y+0.32)))
						# A light upper return over the darker finger recess.
						var shadow := pocket*lerpf(0.27,0.63,smoothstep(-0.42,0.87,q.y))
						var relief := shadow*(1.0-bar)+0.29*bar
						shade += 1.0-feather*maxf(seam*0.32,relief)
				shade /= 16.0
				painted.set_pixel(x,y,Color(shade,shade,shade))
	painted.generate_mipmaps()
	return _grip_patch_copy(legacy,painted)


static func without_sedan_grips(image: Image) -> Image:
	# Parked pickup cache derives from the old shared door texels. The
	# source is generated only on the procedural fallback/verification path.
	return _grip_patch_copy(image,_legacy_moving_image())


static func _grip_patch_copy(legacy: Image, painted: Image) -> Image:
	var patches := [Rect2i(88,100,12,8),Rect2i(112,100,12,8)]
	var bytes := legacy.get_data()
	var detail := painted.get_data()
	for level in 3:
		var step := 1 << level
		var stride := (ATLAS_SIZE >> level)*3
		var base := legacy.get_mipmap_offset(level)
		for patch: Rect2i in patches:
			var first := patch.position/step
			var after := patch.end/step
			for y in range(first.y,after.y):
				var at := base+y*stride+first.x*3
				for channel in (after.x-first.x)*3:
					bytes[at+channel]=detail[at+channel]
	return Image.create_from_data(ATLAS_SIZE,ATLAS_SIZE,true,Image.FORMAT_RGB8,bytes)


# Paint into the unused lower cabin band after mip generation. Preserve every
# byte of legacy glass, rim, door and coarse mixed mips.
static func _with_delivery_gasket(image: Image) -> Image:
	var bytes := image.get_data()
	for level in 3:
		var step := 1 << level
		var start := DELIVERY_GASKET.position / step
		var end := DELIVERY_GASKET.end / step
		var side := ATLAS_SIZE >> level
		var offset := image.get_mipmap_offset(level)
		for y in range(start.y, end.y):
			for x in range(start.x, end.x):
				var p := (Vector2(x, y) + Vector2.ONE * 0.5) * step
				p = (p - Vector2(DELIVERY_GASKET.get_center())) / Vector2(12.0, 6.0)
				var rounded := (p.abs() - Vector2(0.70, 0.54)).max(Vector2.ZERO)
				var fade := smoothstep(0.16, 0.26 + level * 0.10, rounded.length())
				var tone := roundi(lerpf(255.0, 90.0, fade))
				var at := offset + (y * side + x) * 3
				for channel in 3:
					bytes[at + channel] = tone
	return Image.create_from_data(ATLAS_SIZE, ATLAS_SIZE, true, Image.FORMAT_RGB8, bytes)


static func _parked_front_detail(legacy: Image) -> ImageTexture:
	var painted := legacy.duplicate() as Image
	painted.clear_mipmaps()
	for y in CELL_SIZE:
		for x in CELL_SIZE:
			var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / CELL_SIZE
			painted.set_pixel(x, y, _color(Pane.FRONT, point, false, true, true))
	for y in range(CELL_SIZE, CELL_SIZE * 2):
		painted.blit_rect(painted, Rect2i(0, CELL_SIZE - 1, CELL_SIZE, 1), Vector2i(0, y))
	painted.generate_mipmaps()
	var preserved := legacy.get_data()
	var detail := painted.get_data()
	# Keep unrelated atlas cells and the coarse mips byte-identical.
	for level in PARKED_FRONT_DETAIL_MIPS:
		var offset := legacy.get_mipmap_offset(level)
		var stride := (ATLAS_SIZE >> level) * 3
		var row_bytes := (CELL_SIZE >> level) * 3
		for row in ((CELL_SIZE * 2) >> level):
			var start := offset + row * stride
			for channel in row_bytes:
				preserved[start + channel] = detail[start + channel]
	return ImageTexture.create_from_image(Image.create_from_data(
		ATLAS_SIZE, ATLAS_SIZE, true, Image.FORMAT_RGB8, preserved))


static func _parked_cargo_press(point: Vector2) -> Color:
	# Rounded steel fillet fades into the original paint. The upper
	# edge reads in shade but the lower part stays lighter than glass.
	var box := (point - Vector2(0.52, 0.45)).abs() - Vector2(0.35, 0.24)
	var edge := box.max(Vector2.ZERO).length() + minf(maxf(box.x, box.y), 0.0) - 0.045
	# Keep the broad center and lower return in body paint. Tighten only
	# the transition across the rolled edge so the pocket reads as steel.
	var well := 1.0 - smoothstep(-0.038, -0.020, edge)
	var bevel := smoothstep(-0.032, -0.020, edge) * (1.0 - smoothstep(-0.003, 0.022, edge))
	var down := smoothstep(0.29, 0.67, point.y)
	var tone := 1.0 - well * lerpf(0.20, 0.065, down) - bevel * lerpf(0.17, 0.037, down)
	tone += bevel * smoothstep(0.52, 0.74, point.y) * 0.035
	return Color(tone, tone, tone)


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


static func _color(pane: int, point: Vector2, layered_front := false, empty_seats := false,
		molded_seats := false, driver_volume := true) -> Color:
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
				if molded_seats:
					shapes = maxf(_vacant_seatback(point, 0.35), _vacant_seatback(point, 0.71))
				else:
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
	# The existing opaque cabin already contains a driver silhouette.
	# Give the head a muted reflected cheek plane and the collar a
	# shaded shoulder transition. Keep the lower dash and all parked
	# seatback/side glass unchanged; this is not a live passenger model.
	if pane == Pane.FRONT and not empty_seats and driver_volume:
		var cheek := _oval(point, Vector2(0.328, 0.538), Vector2(0.057, 0.101))
		var temple := _oval(point, Vector2(0.385, 0.549), Vector2(0.046, 0.106))
		var collar := _oval(point, Vector2(0.35, 0.717), Vector2(0.115, 0.065))
		cabin = cabin.lerp(Color("#6f6253"), cheek * 0.26 * driver)
		cabin = cabin.lerp(Color("#242d2b"), temple * 0.23 * driver)
		cabin = cabin.lerp(Color("#58605b"), collar * 0.22 * driver)
	return _front_dash(point, cabin) if layered_front else cabin


static func _vacant_seatback(point: Vector2, column: float) -> float:
	var cap := (point - Vector2(column, 0.807)).abs() - Vector2(0.078, 0.080)
	var rim := cap.max(Vector2.ZERO).length() + minf(maxf(cap.x, cap.y), 0.0) - 0.023
	var cushion := (1.0 - smoothstep(0.103, 0.141, absf(point.x - column))) * \
		smoothstep(0.783, 0.872, point.y)
	var headrest := 0.94 * (1.0 - smoothstep(-0.015, 0.024, rim))
	return maxf(headrest, cushion)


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

static func empty_cabin_image() -> Image:
	# Parked traffic cabins show low headrests instead of a driver in
	# the windscreen and forward side panes. Keep the original wheel art,
	# paint grooves, rear glass and baked sky in this shared copy.
	var paint := _legacy_moving_image()
	paint.clear_mipmaps()
	# Restore the legacy scanline before rebuilding parked mipmaps.
	# Reapply the same isolated art tile after the parked glass pass.
	for y in range(DELIVERY_GASKET.position.y, DELIVERY_GASKET.end.y):
		paint.blit_rect(paint, Rect2i(DELIVERY_GASKET.position.x, CELL_SIZE - 1,
			DELIVERY_GASKET.size.x, 1), Vector2i(DELIVERY_GASKET.position.x, y))
	for pane: int in [Pane.FRONT, Pane.SIDE_FRONT]:
		var left := pane * CELL_SIZE
		for y in CELL_SIZE:
			for x in CELL_SIZE:
				var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / CELL_SIZE
				paint.set_pixel(left + x, y, _color(pane, point, false, true))
		for y in range(CELL_SIZE, CELL_SIZE * 2):
			paint.blit_rect(paint, Rect2i(left, CELL_SIZE - 1, CELL_SIZE, 1), Vector2i(left, y))
	paint.generate_mipmaps()
	var parked := _parked_front_detail(paint).get_image()
	return _with_delivery_gasket(parked)


static func panelvan_image(old: Image) -> Image:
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
	return Image.create_from_data(ATLAS_SIZE, ATLAS_SIZE, true, Image.FORMAT_RGB8, original)


static func front_cabin_image(rearview_mirror := true) -> Image:
	# Keep a separately mipmapped tile: filtering cannot mix the
	# moving cabin treatment into a parked pane or a neighboring tile.
	var paint := Image.create_empty(CELL_SIZE, CELL_SIZE, false, Image.FORMAT_RGB8)
	for y in CELL_SIZE:
		for x in CELL_SIZE:
			var point := (Vector2(x, y) + Vector2(0.5, 0.5)) / CELL_SIZE
			paint.set_pixel(x, y, _color(Pane.FRONT, point, true))
	if rearview_mirror:
		paint_rearview_mirror(paint)
	paint.generate_mipmaps()
	return paint


# A small interior mirror below the headliner, painted only into the
# dedicated moving front cabin. No mesh, shader branch, or live reflection.
static func paint_rearview_mirror(paint: Image) -> void:
	for y in range(2, 10):
		for x in range(10, 22):
			var source := paint.get_pixel(x,y)
			var sum := Color(0,0,0,0)
			var covered := false
			for sy in 4:
				for sx in 4:
					var p := Vector2(x,y) + (Vector2(sx,sy)+Vector2.ONE*.5)/4.0
					var stem := (1.0-smoothstep(.30,.78,absf(p.x-16.0))) * smoothstep(2.1,2.8,p.y) * (1.0-smoothstep(5.0,5.8,p.y))
					var q := (p-Vector2(16.0,6.4)).abs()-Vector2(3.65,.97)
					var outer := 1.0-smoothstep(.0,.57,q.max(Vector2.ZERO).length())
					var inner := (1.0-smoothstep(2.75,3.25,absf(p.x-16.0))) * (1.0-smoothstep(.42,.77,absf(p.y-6.35)))
					var tint := Color("#263331").lerp(Color("#708078"),inner*.67)
					var result := source.lerp(Color("#35403b"),stem*.77).lerp(tint,outer*.88)
					covered = covered or stem > 0.0 or outer > 0.0
					sum += result
			if covered:
				paint.set_pixel(x,y,sum/16.0)
