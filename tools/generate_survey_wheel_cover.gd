extends SceneTree
## Regenerate from the original wheel paint using the pinned Godot version:
## godot --headless --path game --script ../tools/generate_survey_wheel_cover.gd -- /absolute/output.zst

const Wheel = preload("res://street/survey_road_wheel.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output wheel-cover path")
		quit(1)
		return
	# Always paint the original, never copy from the checked-in bank.
	var image := Wheel._paint_cover()
	var bytes := image.get_data()
	if (image.get_size() != Vector2i(Wheel.ATLAS_SIZE, Wheel.ATLAS_SIZE)
			or not image.has_mipmaps() or image.get_format() != Image.FORMAT_RGB8
			or bytes.size() != Wheel.COVER_MIP_BYTES):
		push_error("Unexpected survey-wheel cover format")
		quit(1)
		return
	var packed := bytes.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null or packed.is_empty():
		push_error("Cannot write survey-wheel cover bank")
		quit(1)
		return
	file.store_buffer(packed)
	file.close()
	quit()
