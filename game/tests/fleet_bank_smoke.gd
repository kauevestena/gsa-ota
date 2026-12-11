extends SceneTree

const Art = preload("res://street/street_vehicle_art.gd")
const MISSING := "res://street/unavailable_fleet_surface_bank.zst"
const CORRUPT := "user://fleet-source-bank-corrupt.zst"


func _initialize() -> void:
	var rows := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if rows.size() != 4 or not Art._read_fleet_bank(MISSING).is_empty():
		_fail("Stock fleet inventory or missing-file fallback changed")
		return
	var blob := FileAccess.get_file_as_bytes(Art.FLEET_BANK_PATH)
	blob[0] ^= 1
	var file := FileAccess.open(CORRUPT, FileAccess.WRITE)
	if file == null:
		_fail("Could not write damaged-bank fixture")
		return
	file.store_buffer(blob)
	file.close()
	var rejected := Art._read_fleet_bank(CORRUPT).is_empty()
	DirAccess.remove_absolute(CORRUPT)
	if not rejected:
		_fail("The fleet bank accepted damaged data")
		return

	for key in rows:
		var source := Art.new()._surface_arrays(key[0], key[1], key[2])
		if var_to_bytes(source) != var_to_bytes(rows[key]) or not _exact_fresh_car(key, source) or Art._fleet_bank.has(key):
			_fail("Stock bodywork, mesh ownership or one-time consumption changed")
			return
	var custom := [Art.Style.WAGON, Color("#7e456c"), false]
	if not _exact_fresh_car(custom, Art.new()._surface_arrays(custom[0], custom[1], custom[2])):
		_fail("A custom finish did not use procedural geometry")
		return
	Art._fleet_surfaces.clear()
	Art._fleet_bank = Art._read_fleet_bank(MISSING)
	Art._fleet_bank_checked = true
	var stock: Array = rows.keys()[0]
	if not _exact_fresh_car(stock, rows[stock]):
		_fail("Unavailable fleet bank changed the stock fallback")
		return
	print("GSA_OTA_FLEET_BANK_EXACT_PASS ", rows.size())
	quit()


func _exact_fresh_car(key: Array, expected: Array) -> bool:
	var reference := ArrayMesh.new()
	reference.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, expected)
	var a := Art.make_fleet_car(key[0], key[1], key[2])
	var b := Art.make_fleet_car(key[0], key[1], key[2])
	var ok := a.mesh != b.mesh and a.material_override == b.material_override \
		and a.mesh.get_surface_count() == 1 and b.mesh.get_surface_count() == 1 \
		and a.mesh.surface_get_arrays(0) == reference.surface_get_arrays(0) \
		and b.mesh.surface_get_arrays(0) == reference.surface_get_arrays(0) \
		and a.mesh.get_aabb() == reference.get_aabb() and b.mesh.get_aabb() == reference.get_aabb()
	a.free()
	b.free()
	return ok


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
