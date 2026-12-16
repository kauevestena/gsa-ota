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

	# Seed from a validated pixel. Most channels change neither endpoint.
	var red_low := raw[0]
	var green_low := raw[1]
	var blue_low := raw[2]
	var red_high := red_low
	var green_high := green_low
	var blue_high := blue_low
	var black := 0
	var white := 0
	var any_255 := 0
	for offset in range(0, raw.size(), stride):
		if stride == 4 and raw[offset + 3] != 255:
			return {}
		var red := raw[offset]
		var green := raw[offset + 1]
		var blue := raw[offset + 2]
		if red < red_low:
			red_low = red
		elif red > red_high:
			red_high = red
		if green < green_low:
			green_low = green
		elif green > green_high:
			green_high = green
		if blue < blue_low:
			blue_low = blue
		elif blue > blue_high:
			blue_high = blue
		if red == 255 or green == 255 or blue == 255:
			any_255 += 1
			if (red & green & blue) == 255:
				white += 1
		elif (red | green | blue) == 0:
			black += 1

	return {
		"pixels": count, "minimum_rgb8": [red_low, green_low, blue_low],
		"maximum_rgb8": [red_high, green_high, blue_high],
		"all_channels_zero": black, "all_channels_255": white, "any_channel_255": any_255,
		"uniform_codes": red_low == red_high and green_low == green_high and blue_low == blue_high,
	}
