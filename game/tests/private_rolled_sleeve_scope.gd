extends SceneTree
const RAW_SIZE := 202212

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var before := _read(args[0])
	var after := _read(args[1])
	if before.size() != 2 or after.size() != 2 or before[1] != after[1]:
		_fail("Forearms or inventory changed")
		return
	for index in 5:
		if index != 2 and before[0][index] != after[0][index]:
			_fail("An unrelated sleeve changed")
			return
	var a: Array = before[0][2]
	var b: Array = after[0][2]
	for channel in [Mesh.ARRAY_INDEX, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		if a[channel] != b[channel]:
			_fail("Fold changed topology, sampling or skin influences")
			return
	var old: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var grown: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
	var changed := 0
	var cuff := 0
	var max_shift := 0.0
	for i in old.size():
		if is_equal_approx(old[i].y, -0.341):
			cuff += 1
		if old[i] == grown[i]:
			continue
		changed += 1
		max_shift = maxf(max_shift, old[i].distance_to(grown[i]))
		if old[i].y < -0.326 or old[i].y > -0.316:
			_fail("Movement did not stay on the two adjacent rolled cloth rings")
			return
	if changed != 18 or cuff != 9 or max_shift < 0.011 or max_shift > 0.016:
		_fail("The cuff weld or local bunched cloth lost its scope")
		return
	print("GSA_OTA_PRIVATE_ROLL_SCOPE_PASS ", [changed, cuff, max_shift])
	quit()

func _read(path: String) -> Array:
	return bytes_to_var(FileAccess.get_file_as_bytes(path).decompress(RAW_SIZE, FileAccess.COMPRESSION_ZSTD))

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
