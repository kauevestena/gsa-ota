extends SceneTree
const Art = preload("res://street/street_vehicle_art.gd")
const CHANNELS := [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var a := _read(args[0], 686688)
	var b := _read(args[1], 686352)
	if a.size() != 5 or b.size() != 5:
		_fail("Unexpected baked fleet")
		return
	var changed := 0
	var farthest := 0.0
	for key: Array in a:
		if not b.has(key):
			_fail("Missing fleet shape")
			return
		var old: Array = a[key]
		var now: Array = b[key]
		if key[0] != Art.Style.WAGON:
			if old != now:
				_fail("A moving vehicle changed")
				return
			continue
		var before: PackedInt32Array = old[Mesh.ARRAY_INDEX]
		var after: PackedInt32Array = now[Mesh.ARRAY_INDEX]
		if before.size() != after.size():
			_fail("Triangle budget changed")
			return
		for j in before.size():
			var ia := before[j]
			var ib := after[j]
			for ch: int in CHANNELS:
				if old[ch][ia] != now[ch][ib]:
					_fail("Normals, color or texture layout changed")
					return
			if not old[Mesh.ARRAY_NORMAL][ia].is_equal_approx(now[Mesh.ARRAY_NORMAL][ib]):
				_fail("A face left the original glazing plane")
				return
			var from: Vector3 = old[Mesh.ARRAY_VERTEX][ia]
			var to: Vector3 = now[Mesh.ARRAY_VERTEX][ib]
			if from == to:
				continue
			changed += 1
			farthest = maxf(farthest, from.distance_to(to))
			if absf(from.y - to.y) > 0.000001 or to.y < 0.30 or to.y > 0.69 or to.z > -0.12:
				_fail("Moved an outer edge or non-front glazing")
				return
			var normal: Vector3 = old[Mesh.ARRAY_NORMAL][ia]
			if normal.z < -0.9 and absf(from.z - to.z) > 0.000001:
				_fail("Front inset left the existing front plane")
				return
			if absf(normal.x) > 0.9 and absf(from.x - to.x) > 0.000001:
				_fail("Side inset left the existing side plane")
				return
	if changed < 20 or farthest < 0.02 or farthest > 0.05:
		_fail("Front glass inset outside scope")
		return
	print("GSA_OTA_PRIVATE_ESTATE_PILLAR_PASS %d occurrences, %.1f mm." % [changed, farthest * 1000.0])
	quit()

func _read(path: String, size: int) -> Dictionary:
	return bytes_to_var(FileAccess.get_file_as_bytes(path).decompress(size, FileAccess.COMPRESSION_ZSTD))

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
