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
	print("GSA_OTA_HIST01_RGB_CODES_PASS")
	quit()
