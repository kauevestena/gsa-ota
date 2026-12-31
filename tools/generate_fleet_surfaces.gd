extends SceneTree
## Bake the exact original mesh arrays for the three stock moving cars and depot wagon.

const Art = preload("res://street/street_vehicle_art.gd")
const STOCK := [[Art.Style.HATCHBACK, Color("#815c50"), false],
	[Art.Style.SEDAN, Color("#667782"), false],
	[Art.Style.SEDAN, Color("#a58a4d"), true],
	[Art.Style.WAGON, Color("#826f58"), true],
	[Art.Style.DELIVERY, Color("#8a9986"), false]]


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1:
		push_error("Specify one output fleet surface bank path")
		quit(1)
		return
	var rows := {}
	for key in STOCK:
		rows[key] = Art.new()._surface_arrays(key[0], key[1], key[2])
	var raw := var_to_bytes(rows)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(arguments[0], FileAccess.WRITE)
	if file == null or packed.is_empty():
		push_error("Cannot write fleet surface bank")
		quit(1)
		return
	file.store_buffer(packed)
	file.close()
	print("GSA_OTA_FLEET_BANK_GENERATED %d %d %d" % [rows.size(), raw.size(), packed.size()])
	quit()
