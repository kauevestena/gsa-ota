extends RefCounted
## Small original diffuse patterns. The horizontal axis wraps around the body:
## back is x=24, front x=72. Details are cloth colour, not decal meshes.

const LOOKS := ["work jacket", "crossbody commuter", "dock worker", "track jacket", "quilted vest"]


static func cloth_tone(color: Color, look: int, surveyor: bool) -> Color:
	if surveyor:
		return Color("#646851")
	if look == 2:
		return color.lerp(Color("#906a4d"), 0.52)
	if look == 3:
		return color.lerp(Color("#4a6071"), 0.70)
	if look == 4:
		return color.darkened(0.13)
	return color


static func texture(base: Color, look: int, surveyor: bool) -> ImageTexture:
	var img := Image.create(96, 96, false, Image.FORMAT_RGB8)
	img.fill(base)
	for y in 96:
		for x in 96:
			var grain := (float((x * 29 + y * 37 + x * y * 7) % 19) - 9.0) / 350.0
			var fade := 0.044 * sin(PI * y / 96.0)
			img.set_pixel(x, y, base.lightened(fade + maxf(0.0, grain)).darkened(maxf(0.0, -grain)))
	var shade := base.darkened(0.24)
	var thread := base.lightened(0.16)
	_block(img, 0, 88, 96, 2, shade)
	_block(img, 0, 90, 96, 5, base.darkened(0.12))
	match look:
		0:
			_block(img, 71, 14, 2, 74, shade)
			_pocket(img, 61, 42, 8, 15, shade, thread)
			_pocket(img, 76, 42, 8, 15, shade, thread)
		1:
			# Broad diagonal sling over a soft button-front jacket.
			_block(img, 71, 18, 2, 71, shade)
			for y in range(23, 85):
				_block(img, 64 + floori((y - 23) * 0.26), y, 4, 1, Color("#463a31"))
				_block(img, 32 - floori((y - 23) * 0.26), y, 4, 1, Color("#463a31"))
			_pocket(img, 78, 69, 10, 16, Color("#47382e"), Color("#8a7458"))
		2:
			# Faded crew tee with a two-tone shoulder yoke and small patch pocket.
			_block(img, 0, 17, 96, 11, base.lightened(0.15))
			_block(img, 0, 28, 96, 2, thread)
			_pocket(img, 77, 39, 8, 13, shade, thread)
		3:
			_block(img, 71, 13, 2, 73, Color("#c6c1ab"))
			for x in [2, 45, 49, 92]:
				_block(img, x, 21, 3, 66, Color("#a2a79a"))
			_block(img, 0, 36, 96, 2, Color("#a2a79a"))
		4:
			_block(img, 0, 17, 96, 70, base.lightened(0.10))
			for y in [29, 43, 57, 71, 86]:
				_block(img, 0, y, 96, 2, shade)
			_block(img, 71, 19, 2, 67, shade)
	if surveyor:
		# Slightly faded survey utility vest, seen from the chase camera too.
		var khaki := Color("#a49869")
		var tape := Color("#c9bb83")
		for x in [10, 31, 58, 79]:
			_block(img, x, 12, 9, 71, khaki)
			_block(img, x + 2, 23, 2, 43, tape)
		_block(img, 0, 65, 96, 4, tape)
		_pocket(img, 60, 43, 9, 15, shade, Color("#d3c399"))
		_pocket(img, 76, 46, 10, 14, shade, Color("#d3c399"))
		_block(img, 67, 31, 11, 5, Color("#d1c6a6"))
		_block(img, 19, 38, 13, 5, Color("#d1c6a6"))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _pocket(img: Image, x: int, y: int, w: int, h: int, shade: Color, thread: Color) -> void:
	_block(img, x, y, w, h, shade)
	_block(img, x + 1, y + 2, w - 2, h - 3, shade.lightened(0.16))
	_block(img, x, y, w, 2, thread)


static func _block(img: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), color)
