extends SceneTree
## Serialize exact RGB8 torso pixels and all mip levels for the depot cast.

const Wardrobe = preload("res://street/street_wardrobe.gd")
const STOCK_JACKETS := [Color("#84754d"), Color("#536267"), Color("#735049"), Color("#3a625d"), Color("#585e53")]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output torso-atlas bank path")
		quit(1)
		return
	var keys: Array = [[Wardrobe.cloth_tone(Color.WHITE, 0, true), 0, true]]
	for look in STOCK_JACKETS.size():
		keys.append([Wardrobe.cloth_tone(STOCK_JACKETS[look], look, false), look, false])
	var rows := {}
	for key in keys:
		rows[key] = Wardrobe._paint_torso(key[0], key[1], key[2]).get_data()
	var raw := var_to_bytes(rows)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null or packed.is_empty():
		push_error("Cannot write torso-atlas bank")
		quit(1)
		return
	file.store_buffer(packed)
	file.close()
	print("GSA_OTA_TORSO_BANK_GENERATED %d %d %d" % [rows.size(), raw.size(), packed.size()])
	quit()
