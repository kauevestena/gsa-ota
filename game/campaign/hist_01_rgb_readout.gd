extends RefCounted
## Literal decoded renderer RGB codes, not sensor radiometry or QC.
## The native evidence desk calls this only when a player requests it.

const Sensor := preload("res://campaign/hist_01_raw_image.gd")


static func measure(image: Image) -> Dictionary:
	if image == null or image.is_empty():
		return {}
	var count := image.get_width() * image.get_height()
	if count <= 0 or count > Sensor.IMAGE_SIZE.x * Sensor.IMAGE_SIZE.y or image.has_mipmaps():
		return {}
	var stride := 0
	match image.get_format():
		Image.FORMAT_RGB8:
			stride = 3
		Image.FORMAT_RGBA8:
			stride = 4
		_:
			return {}
	var raw := image.get_data()
	if raw.size() != count * stride:
		return {}

	var red_low := 255
	var green_low := 255
	var blue_low := 255
	var red_high := 0
	var green_high := 0
	var blue_high := 0
	var black := 0
	var white := 0
	var any_255 := 0
	for offset in range(0, raw.size(), stride):
		if stride == 4 and raw[offset + 3] != 255:
			return {}
		var red := raw[offset]
		var green := raw[offset + 1]
		var blue := raw[offset + 2]
		red_low = mini(red_low, red)
		red_high = maxi(red_high, red)
		green_low = mini(green_low, green)
		green_high = maxi(green_high, green)
		blue_low = mini(blue_low, blue)
		blue_high = maxi(blue_high, blue)
		if red == 0 and green == 0 and blue == 0:
			black += 1
		if red == 255 and green == 255 and blue == 255:
			white += 1
		if red == 255 or green == 255 or blue == 255:
			any_255 += 1

	return {
		"pixels": count, "minimum_rgb8": [red_low, green_low, blue_low],
		"maximum_rgb8": [red_high, green_high, blue_high],
		"all_channels_zero": black, "all_channels_255": white, "any_channel_255": any_255,
		"uniform_codes": red_low == red_high and green_low == green_high and blue_low == blue_high,
	}
