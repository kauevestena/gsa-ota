extends SceneTree
const Layout = preload("res://campaign/hist_09_serra_layout.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		return _fail("Supply the pinned shared layout.json")
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not source is Dictionary or source.get("suite") != "hist-09-original-layout/0.1.0":
		return _fail("Wrong shared layout")
	var sites: Array = source.get("sites", [])
	if sites.size() != 6 or Layout.SITES.size() != 6:
		return _fail("Source must have six original marks")
	var keys := ["published_prism_enu_m", "station_a_ground_enu_m", "station_b_ground_enu_m"]
	for i in sites.size():
		if sites[i].get("id") != "serra_divisa_marco_%02d" % (i + 1):
			return _fail("Original mark identifier mismatch")
		for field in keys.size():
			if not _point_matches(Layout.SITES[i][field], sites[i].get(keys[field])):
				return _fail("Original triple mismatch for mark %d" % (i + 1))
	var pads: Array = source.get("upload_pad_ground_enu_m", [])
	if pads.size() != 2 or not _point_matches(Layout.UPLOAD_PAD_GROUND[0], pads[0]) \
			or not _point_matches(Layout.UPLOAD_PAD_GROUND[1], pads[1]):
		return _fail("Original ground pad mismatch")
	print("GSA_OTA_HIST09_ORIGINAL_LAYOUT_PASS 20")
	quit(0)


func _point_matches(expected: Array, actual: Variant) -> bool:
	if not actual is Array or actual.size() != 3:
		return false
	for i in 3:
		if not (actual[i] is int or actual[i] is float) or absf(float(actual[i]) - float(expected[i])) > 0.000000001:
			return false
	return true


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
