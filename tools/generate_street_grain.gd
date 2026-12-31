extends SceneTree
## Produce the original RGB8 street-grain mip chains without loading the bank.

const Street = preload("res://street/street.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output street-grain bank path")
		quit(1)
		return
	Street._grain_bank_attempted = true
	var builder := Street.new()
	var raw := PackedByteArray()
	for strength: float in Street.GRAIN_STOCK:
		var image := builder._grain_image(strength)
		if image.get_format() != Image.FORMAT_RGB8 or image.get_data().size() != Street.GRAIN_CHAIN_SIZE:
			builder.free()
			push_error("Unexpected street-grain mip layout")
			quit(1)
			return
		raw.append_array(image.get_data())
	builder.free()
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if out == null or packed.is_empty():
		push_error("Cannot write street-grain bank")
		quit(1)
		return
	out.store_buffer(packed)
	out.close()
	print("GSA_OTA_STREET_GRAIN_BANK_GENERATED %d %d %d" % [Street.GRAIN_STOCK.size(), raw.size(), packed.size()])
	quit()
