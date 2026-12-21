extends RefCounted

const Art = preload("res://street/street_vehicle_art.gd")
const PAINT := Color("#815c50")
const CORRUPT := "user://disposable-invalid-fleet-bank.zst"


static func run(tree: SceneTree) -> void:
	var rows := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	var expected: Array = rows.get([Art.Style.HATCHBACK, PAINT, false], [])
	var base_script: Script = Art
	if not OS.has_feature("template") or base_script.has_source_code() or expected.is_empty():
		tree.quit(1)
		return
	var reference := ArrayMesh.new()
	reference.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, expected)
	var exact_arrays := reference.surface_get_arrays(0)
	var car := Art.make_fleet_car(Art.Style.HATCHBACK, PAINT)
	if car.mesh.surface_get_arrays(0) != exact_arrays or Art._fallback_builder != null:
		car.free()
		tree.quit(2)
		return
	car.free()
	var blob := FileAccess.get_file_as_bytes(Art.FLEET_BANK_PATH)
	blob[0] ^= 1
	var file := FileAccess.open(CORRUPT, FileAccess.WRITE)
	if file == null:
		tree.quit(3)
		return
	file.store_buffer(blob)
	file.close()
	var invalid := Art._read_fleet_bank(CORRUPT)
	DirAccess.remove_absolute(CORRUPT)
	if not invalid.is_empty():
		tree.quit(4)
		return
	Art._fleet_surfaces.clear()
	Art._fleet_bank = invalid
	Art._fleet_bank_checked = true
	car = Art.make_fleet_car(Art.Style.HATCHBACK, PAINT)
	var exact := car.mesh.surface_get_arrays(0) == exact_arrays
	car.free()
	if not exact or Art._fallback_builder == null or Art._fallback_builder.has_source_code():
		tree.quit(5)
		return
	print("GSA_PRIVATE_PACKAGED_FLEET_FALLBACK_PASS")
	tree.quit()
