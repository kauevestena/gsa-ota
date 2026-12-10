extends SceneTree
## From the repository root after importing with Godot 4.7.2:
## godot --headless --path game --script ../tools/generate_vehicle_atlases.gd -- /absolute/output.zst

const Glass = preload("res://street/street_traffic_glass.gd")


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output atlas-bank path")
		quit(1)
		return
	# The generator must exercise the procedural fallback, even when a
	# bank exists. Otherwise validating the bank would only copy itself.
	Glass._bank_checked = true
	var textures := [Glass.atlas(), Glass.empty_cabin_atlas(), Glass.parked_panelvan_atlas(), Glass.front_cabin()]
	var bundle := PackedByteArray()
	for slot in textures.size():
		var image: Image = textures[slot].get_image()
		var size := Glass.CELL_SIZE if slot == 3 else Glass.ATLAS_SIZE
		var bytes := image.get_data()
		if (image.get_size() != Vector2i(size, size) or not image.has_mipmaps()
				or image.get_format() != Image.FORMAT_RGB8 or bytes.size() != Glass.ATLAS_BANK_SIZES[slot]):
			push_error("Unexpected vehicle atlas format")
			quit(1)
			return
		bundle.append_array(bytes)
	var packed := bundle.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null or packed.is_empty():
		push_error("Cannot write vehicle atlas bank")
		quit(1)
		return
	file.store_buffer(packed)
	file.close()
	quit()
