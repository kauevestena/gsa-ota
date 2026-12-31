extends SceneTree
## With pinned Godot, after importing the game:
## godot --headless --path game --script "$PWD/tools/generate_walkwear_swatches.gd" -- "$PWD/game/street/walkwear_swatches.zst"
const Wardrobe = preload("res://street/street_wardrobe.gd")
const TROUSERS := [Color("#3a4340"), Color("#424247"), Color("#424950"), Color("#343d3f"), Color("#a09278")]
const TRACK_SKIN := Color("#855942")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output swatch-bank path")
		quit(1)
		return
	var colors := {}
	var field := Color("#3a454c")
	colors[["trousers", field, 0, true, Color.TRANSPARENT]] = Wardrobe._paint_trousers(field, 0, true, Color.TRANSPARENT).get_data()
	for look in TROUSERS.size():
		var skin := TRACK_SKIN if look == 3 else Color.TRANSPARENT
		colors[["trousers", TROUSERS[look], look, false, skin]] = Wardrobe._paint_trousers(TROUSERS[look], look, false, skin).get_data()
	var dock := Wardrobe.cloth_tone(Color("#735049"), 2, false)
	var track := Wardrobe.cloth_tone(Color("#3a625d"), 3, false)
	colors[["dock", dock]] = Wardrobe._paint_dock_sleeve(dock).get_data()
	colors[["track", track]] = Wardrobe._paint_track_sleeve(track).get_data()
	var coat := Color("#795445")
	colors[["coat", coat]] = Wardrobe._paint_coat_sleeve(coat).get_data()
	var field_sleeve := Wardrobe.cloth_tone(Color.WHITE, 0, true)
	colors[["field", field_sleeve]] = Wardrobe._paint_field_sleeve(field_sleeve).get_data()
	var quilt_sleeve := Wardrobe.cloth_tone(Color("#585e53"), 4, false)
	colors[["quilt", quilt_sleeve]] = Wardrobe._paint_quilt_sleeve(quilt_sleeve).get_data()
	var raw := var_to_bytes(colors)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null or packed.is_empty():
		push_error("Could not write swatch bank")
		quit(2)
		return
	file.store_buffer(packed)
	file.close()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	print("WALKWEAR_BANK_GENERATED ", colors.size(), " ", raw.size(), " ", packed.size(), " ", digest.finish().hex_encode())
	quit()
