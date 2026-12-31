extends SceneTree
const Layout = preload("res://campaign/hist_05_reference_map.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		return _fail("Supply the pinned shared Bus Corridor layout.json")
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not source is Dictionary or source.get("suite") != "hist-05-original-layout/0.1.0" \
			or source.get("lane_half_width_m") != Layout.HALF_WIDTH \
			or source.get("legs_enu_m", []).size() != Layout.LEGS.size() \
			or source.get("stop_signs", []).size() != Layout.STOPS.size():
		return _fail("Wrong original Bus Corridor reference")
	for i in Layout.LEGS.size():
		var leg: Dictionary = source.legs_enu_m[i]
		if not _same(Layout.LEGS[i][0], leg.start) or not _same(Layout.LEGS[i][1], leg.end):
			return _fail("Original centerline endpoint changed")
	for i in Layout.STOPS.size():
		if not _same(Layout.STOPS[i], source.stop_signs[i].center_enu_m) or Layout.contains(Layout.STOPS[i]):
			return _fail("The roadside sign must be separate from the lane")
	if source.horizontal_probes.size() != 12:
		return _fail("Missing lane membership probes")
	for probe: Dictionary in source.horizontal_probes:
		if Layout.contains(probe.point_enu_m) != probe.in_lane:
			return _fail("Lane witness failed: " + str(probe.id))
	print("GSA_OTA_HIST05_ORIGINAL_LAYOUT_PASS 12")
	quit(0)


func _same(a: Array, b: Array) -> bool:
	return b.size() == 3 and a[0] == b[0] and a[1] == b[1] and a[2] == b[2]


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
