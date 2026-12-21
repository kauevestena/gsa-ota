extends SceneTree
const Art = preload("res://street/street_vehicle_art.gd")


func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.size() != 2:
		_fail("Give stock and candidate banks")
		return
	var stock := _read(paths[0])
	var candidate := _read(paths[1])
	if stock.size() != 5 or candidate.size() != 5:
		_fail("The banks must each contain five meshes")
		return
	var count := 0
	for key: Array in stock:
		if not candidate.has(key):
			_fail("Fleet key lost")
			return
		var a: Array = stock[key]
		var b: Array = candidate[key]
		if key[0] != Art.Style.WAGON:
			if a != b:
				_fail("An unrelated vehicle changed")
				return
			continue
		for channel in Mesh.ARRAY_MAX:
			if channel != Mesh.ARRAY_COLOR and a[channel] != b[channel]:
				_fail("Geometry, normals, UVs or indexing changed")
				return
		for i in a[Mesh.ARRAY_COLOR].size():
			if a[Mesh.ARRAY_COLOR][i] == b[Mesh.ARRAY_COLOR][i]:
				continue
			var vertex: Vector3 = a[Mesh.ARRAY_VERTEX][i]
			var tag: Vector2 = a[Mesh.ARRAY_TEX_UV2][i]
			if tag.x != 0.0 or absf(vertex.x) < .882 or absf(vertex.x) > .9491 					or absf(absf(vertex.z) - 1.2) > .35:
				_fail("Paint departed from the tyre and wheel hub")
				return
			count += 1
	if count <= 0:
		_fail("No wheel changes in the candidate bank")
		return
	print("GSA_OTA_PRIVATE_ESTATE_WHEEL_SCOPE_PASS ", count)
	quit()


func _read(path: String) -> Dictionary:
	return bytes_to_var(FileAccess.get_file_as_bytes(path).decompress(685360, FileAccess.COMPRESSION_ZSTD))


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
