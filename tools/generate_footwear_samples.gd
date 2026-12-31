extends SceneTree
## With the pinned Godot, run from the repo root after importing the game:
## godot --headless --path game --script "$PWD/tools/generate_footwear_samples.gd" -- "$PWD/game/street/footwear_samples.zst"
## Update the packed digest and lengths in street_footwear.gd after changing the recipe.
const Footwear = preload("res://street/street_footwear.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one footwear-bank output path")
		quit(1)
		return
	var rows: Array = []
	for style in Footwear.CUTS.size():
		for side: float in [-1.0, 1.0]:
			rows.append(Footwear._build_arrays(style, side, Footwear.STREET_SOLE_HEIGHT))
	var raw := var_to_bytes(rows)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if out == null or packed.is_empty():
		push_error("Could not write the footwear bank")
		quit(1)
		return
	out.store_buffer(packed)
	out.close()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(packed)
	print("FOOTWEAR_GENERATE ", rows.size(), " ", raw.size(), " ", packed.size(), " ", hash.finish().hex_encode())
	quit()
