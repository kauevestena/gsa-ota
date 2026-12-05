extends SceneTree
## The runner receives inputs only. The external shared evaluator owns expectations.

const Camera := preload("res://science/camera_kernel.gd")
const Frame := preload("res://science/map_frame.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		_fail("Expected INPUT_JSON OUTPUT_JSON FULL_GIT_SHA")
		return
	var bytes := FileAccess.get_file_as_bytes(args[0])
	var data: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not data is Dictionary or data.get("suite") != "mms-camera/0.2.0":
		_fail("Invalid camera fixture")
		return
	if not _frame_check():
		_fail("ENU origin-relative frame round trip failed")
		return
	var cases: Dictionary = {}
	for id in data.cases:
		var case: Dictionary = data.cases[id]
		match case.op:
			"project": cases[id] = Camera.project(data.cameras[case.camera], case.point_m)
			"ray": cases[id] = Camera.ray(data.cameras[case.camera], case.pixel)
			"triangulate": cases[id] = Camera.triangulate(case.a, case.b)
			_:
				_fail("Unknown camera operation: " + str(case.op))
				return
	var digest := HashingContext.new()
	if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(bytes) != OK:
		_fail("Unable to hash input bytes")
		return
	var output := FileAccess.open(args[1], FileAccess.WRITE)
	if output == null:
		_fail("Unable to open camera evidence")
		return
	output.store_string(JSON.stringify({
		"suite": data.suite, "implementation": "gsa-ota", "revision": args[2],
		"runtime": "Godot " + Engine.get_version_info().string,
		"input_sha256": digest.finish().hex_encode(), "cases": cases,
	}, "\t", true, true) + "\n")
	output.close()
	quit()


func _frame_check() -> bool:
	var origin := PackedFloat64Array([500000.0, 7400000.0, 100.0])
	var enu := PackedFloat64Array([500000.125, 7400000.25, 100.5])
	var local := Frame.to_local(enu, origin)
	return local == Vector3(0.125, 0.5, -0.25) and Frame.to_enu(local, origin) == enu


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
