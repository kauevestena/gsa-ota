extends SceneTree

const Art = preload("res://street/street_vehicle_art.gd")
const PAINT := Color("#815c50")
const CORRUPT := "user://disposable-invalid-fleet-bank.zst"


func _initialize() -> void:
	var rows := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	var expected: Array = rows.get([Art.Style.HATCHBACK, PAINT, false], [])
	var base_script: Script = Art
	if not OS.has_feature("template") or base_script.has_source_code() or expected.is_empty():
		quit(1)
		return
	var car := Art.make_fleet_car(Art.Style.HATCHBACK, PAINT)
	if var_to_bytes(car.mesh.surface_get_arrays(0)) != var_to_bytes(expected) or Art._fallback_builder != null:
		car.free()
		quit(2)
		return
	car.free()
	var blob := FileAccess.get_file_as_bytes(Art.FLEET_BANK_PATH)
	blob[0] ^= 1
	var file := FileAccess.open(CORRUPT, FileAccess.WRITE)
	if file == null:
		quit(3)
		return
	file.store_buffer(blob)
	file.close()
	var invalid := Art._read_fleet_bank(CORRUPT)
	DirAccess.remove_absolute(CORRUPT)
	if not invalid.is_empty():
		quit(4)
		return
	Art._fleet_surfaces.clear()
	Art._fleet_bank = invalid
	Art._fleet_bank_checked = true
	car = Art.make_fleet_car(Art.Style.HATCHBACK, PAINT)
	var exact := var_to_bytes(car.mesh.surface_get_arrays(0)) == var_to_bytes(expected)
	car.free()
	if not exact or Art._fallback_builder == null or Art._fallback_builder.has_source_code():
		quit(5)
		return
	print("GSA_PRIVATE_PACKAGED_FLEET_FALLBACK_PASS")
	quit()
