extends SceneTree
## Exact small RGB byte fixtures, independent of the native route witness.

const RGB := preload("res://campaign/hist_01_rgb_readout.gd")


func _initialize() -> void:
	var data := PackedByteArray([0, 0, 0, 255, 255, 255, 255, 12, 2, 4, 5, 6])
	var source := Image.create_from_data(2, 2, false, Image.FORMAT_RGB8, data)
	var result := RGB.measure(source)
	var expected := {
		"pixels": 4, "minimum_rgb8": [0, 0, 0], "maximum_rgb8": [255, 255, 255],
		"all_channels_zero": 1, "all_channels_255": 1, "any_channel_255": 2,
		"uniform_codes": false,
	}
	var uniform := Image.create_from_data(2, 1, false, Image.FORMAT_RGB8,
		PackedByteArray([17, 23, 41, 17, 23, 41]))
	var uniform_result := RGB.measure(uniform)
	var untrusted_alpha := Image.create_from_data(1, 1, false, Image.FORMAT_RGBA8,
		PackedByteArray([255, 255, 255, 254]))
	var rgba := Image.create_from_data(1, 1, false, Image.FORMAT_RGBA8,
		PackedByteArray([255, 255, 255, 255]))
	var rgba_result := RGB.measure(rgba)
	var fall_then_rise := PackedByteArray([201, 255, 84, 255, 2, 199, 1, 255, 255, 255, 0, 84])
	var crossed := Image.create_from_data(4, 1, false, Image.FORMAT_RGB8, fall_then_rise)
	var crossed_expected := {
		"pixels": 4, "minimum_rgb8": [1, 0, 84], "maximum_rgb8": [255, 255, 255],
		"all_channels_zero": 0, "all_channels_255": 0, "any_channel_255": 4,
		"uniform_codes": false,
	}
	var descending := Image.create_from_data(2, 1, false, Image.FORMAT_RGBA8,
		PackedByteArray([193, 80, 54, 255, 25, 15, 3, 255]))
	var descending_result := RGB.measure(descending)
	var late_alpha := Image.create_from_data(2, 1, false, Image.FORMAT_RGBA8,
		PackedByteArray([193, 80, 54, 255, 25, 15, 3, 254]))
	if result != expected or source.get_data() != data or not uniform_result.get("uniform_codes", false) \
			or uniform_result.get("minimum_rgb8") != [17, 23, 41] \
			or uniform_result.get("all_channels_zero") != 0 or uniform_result.get("any_channel_255") != 0 \
			or not RGB.measure(null).is_empty() or not RGB.measure(untrusted_alpha).is_empty() \
			or not RGB.measure(Image.create(1, 1, false, Image.FORMAT_RF)).is_empty() \
			or rgba_result.get("all_channels_255") != 1 or rgba_result.get("any_channel_255") != 1 \
			or RGB.measure(crossed) != crossed_expected or crossed.get_data() != fall_then_rise \
			or descending_result.get("minimum_rgb8") != [25, 15, 3] \
			or descending_result.get("maximum_rgb8") != [193, 80, 54] \
			or not RGB.measure(late_alpha).is_empty():
		printerr("Literal RGB8 counter failed its exact/unsupported-input fixture")
		quit(1)
		return
	# Odd-sized ranges ensure neither side duplicates or drops the split pixel.
	# Put the distinct extrema and refusal at different ends of the image.
	var count := 319 * 255
	var raw := PackedByteArray()
	raw.resize(count * 4)
	for i in count:
		raw[i * 4] = 9
		raw[i * 4 + 1] = 7
		raw[i * 4 + 2] = 5
		raw[i * 4 + 3] = 255
	raw[0] = 255
	raw[(count >> 1) * 4] = 0
	raw[(count >> 1) * 4 + 1] = 0
	raw[(count >> 1) * 4 + 2] = 0
	raw[-4] = 255
	raw[-3] = 255
	raw[-2] = 255
	var large := Image.create_from_data(319, 255, false, Image.FORMAT_RGBA8, raw)
	var expected_large := {"pixels": count, "minimum_rgb8": [0, 0, 0],
		"maximum_rgb8": [255, 255, 255], "all_channels_zero": 1,
		"all_channels_255": 1, "any_channel_255": 2, "uniform_codes": false}
	if RGB.measure(large) != expected_large or large.get_data() != raw:
		printerr("RGB split missed or duplicated a pixel.")
		quit(1)
		return
	# Refuse nonopaque bytes on either side of the threaded boundary,
	# including the first and final pixels.
	for pixel in [0, (count >> 1) - 1, count >> 1, count - 1]:
		raw[pixel * 4 + 3] = 254
		var invalid := Image.create_from_data(319, 255, false, Image.FORMAT_RGBA8, raw)
		if not RGB.measure(invalid).is_empty() or invalid.get_data() != raw:
			printerr("RGB split accepted or changed a nonopaque pixel at ", pixel)
			quit(1)
			return
		raw[pixel * 4 + 3] = 255
	# Preserve independent channel extrema and exact equality counts
	# across the threaded split and both supported packed formats.
	var mixed := PackedByteArray()
	mixed.resize(count * 3)
	for i in count:
		var start := i * 3
		mixed[start] = 17
		mixed[start + 1] = 51
		mixed[start + 2] = 91
	mixed[0] = 255
	mixed[(count >> 1) * 3 + 1] = 0
	mixed[(count >> 1) * 3 + 2] = 255
	mixed[-3] = 0
	mixed[-2] = 255
	mixed[-1] = 17
	var rgb_mixed := Image.create_from_data(319, 255, false, Image.FORMAT_RGB8, mixed)
	var exact_mixed := {"pixels": count, "minimum_rgb8": [0, 0, 17],
		"maximum_rgb8": [255, 255, 255], "all_channels_zero": 0, "all_channels_255": 0,
		"any_channel_255": 3, "uniform_codes": false}
	if RGB.measure(rgb_mixed) != exact_mixed or rgb_mixed.get_data() != mixed:
		printerr("Packed RGB reduction mixed channel extrema or changed the source.")
		quit(1)
		return
	print("GSA_OTA_HIST01_MIXED_RGB_REDUCTION_PASS")
	print("GSA_OTA_HIST01_RGB_CODES_PASS")
	quit()
