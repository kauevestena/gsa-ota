extends SceneTree

const Art = preload("res://street/street_vehicle_art.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var stock = bytes_to_var(FileAccess.get_file_as_bytes(args[0]).decompress(685360, FileAccess.COMPRESSION_ZSTD))
	var candidate = bytes_to_var(FileAccess.get_file_as_bytes(args[1]).decompress(int(args[2]), FileAccess.COMPRESSION_ZSTD))
	if not stock is Dictionary or not candidate is Dictionary or stock.size() != 5 or candidate.size() != 5:
		_fail("Expected five exact fleet rows"); return
	var changes := 0
	for key in stock:
		if key[0] != Art.Style.DELIVERY:
			if stock[key] != candidate.get(key):
				_fail("Changed another vehicle"); return
			continue
		var a: Array = stock[key]
		var b: Array = candidate[key]
		var ia: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var ib: PackedInt32Array = b[Mesh.ARRAY_INDEX]
		if ia.size() != ib.size():
			_fail("Changed the delivery triangle count"); return
		for i in ia.size():
			var av: Vector3 = a[Mesh.ARRAY_VERTEX][ia[i]]
			var bv: Vector3 = b[Mesh.ARRAY_VERTEX][ib[i]]
			if a[Mesh.ARRAY_TEX_UV][ia[i]] != b[Mesh.ARRAY_TEX_UV][ib[i]] or \
					a[Mesh.ARRAY_TEX_UV2][ia[i]] != b[Mesh.ARRAY_TEX_UV2][ib[i]]:
				_fail("Changed atlas mapping or wheel tags"); return
			if av != bv or a[Mesh.ARRAY_COLOR][ia[i]] != b[Mesh.ARRAY_COLOR][ib[i]] or \
					a[Mesh.ARRAY_NORMAL][ia[i]] != b[Mesh.ARRAY_NORMAL][ib[i]]:
				if av.x != bv.x or av.z != bv.z or av.z < -1.861 or av.z > -1.25 or av.y < 0.140 or \
						av.y > 0.30 or bv.y < av.y or bv.y - av.y > 0.03401 or \
						(bv.y != av.y and bv.x != 0.0) or a[Mesh.ARRAY_TEX_UV2][ia[i]] != Art.PAINT_TAG:
					_fail("Changed geometry or pigment outside the short painted hood"); return
				changes += 1
	if changes < 12 or changes > 85:
		_fail("Unexpected number of authored vertices: %d" % changes); return
	print("GSA_OTA_PRIVATE_DELIVERY_BONNET_SCOPE_PASS ", changes)
	quit()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
