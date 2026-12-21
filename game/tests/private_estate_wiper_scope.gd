extends SceneTree
const Art = preload("res://street/street_vehicle_art.gd")
const CHANNELS := [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		_fail("Give the exact stock and candidate banks")
		return
	var stock := _read(args[0],685360)
	var candidate := _read(args[1],686688)
	if stock.size() != 5 or candidate.size() != 5:
		_fail("Unexpected fleet key count")
		return
	for k: Array in stock:
		if not candidate.has(k):
			_fail("Unexpected missing fleet key")
			return
		var a: Array = stock[k]
		var b: Array = candidate[k]
		if k[0] != Art.Style.WAGON:
			if a != b:
				_fail("An unrelated fleet shape changed")
				return
			continue
		var old_indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var new_indices: PackedInt32Array = b[Mesh.ARRAY_INDEX]
		if new_indices.size() - old_indices.size() != 24:
			_fail("Expected exactly eight new cowl triangles")
			return
		var before := 0
		for after in range(0,new_indices.size(),3):
			if before < old_indices.size() and _same_triangle(a,b,before,after):
				before += 3
				continue
			for i in 3:
				var at: Vector3 = b[Mesh.ARRAY_VERTEX][new_indices[after + i]]
				var base := lerpf(-1.08,-0.58,inverse_lerp(0.274,0.717,at.y))
				var proud := base - at.z
				if absf(at.x) > .59 or at.y < .29 or at.y > .42 or proud < .0065 or proud > .0115 \
						or b[Mesh.ARRAY_NORMAL][new_indices[after + i]].z > -.60:
					_fail("A change is not on an authored cowl strip")
					return
		if before != old_indices.size():
			_fail("The existing estate faces changed")
			return
	print("GSA_OTA_PRIVATE_ESTATE_WIPER_SCOPE_PASS 8")
	quit()


func _same_triangle(a: Array,b: Array,old_at: int,new_at: int) -> bool:
	for i in 3:
		var ia: int = a[Mesh.ARRAY_INDEX][old_at + i]
		var ib: int = b[Mesh.ARRAY_INDEX][new_at + i]
		for field in CHANNELS:
			if a[field][ia] != b[field][ib]:
				return false
	return true


func _read(path: String,size: int) -> Dictionary:
	return bytes_to_var(FileAccess.get_file_as_bytes(path).decompress(size,FileAccess.COMPRESSION_ZSTD))


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
