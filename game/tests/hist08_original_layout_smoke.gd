extends SceneTree
const Layout = preload("res://campaign/hist_08_reference_map.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		return _fail("Supply the pinned original Night of Rain layout.json")
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not source is Dictionary or source.get("suite") != "hist-08-original-layout/0.1.0" \
			or source.get("mission") != "HIST-08" or source.get("area") != "waterfront_rain_avenue":
		return _fail("Wrong original Night of Rain fixture")
	var axis: Array = source.centerline_enu_m
	if axis.size() != 2 or not _same(axis[0], [Layout.WEST, Layout.NORTH, Layout.ROAD_UP]) \
			or not _same(axis[1], [Layout.EAST, Layout.NORTH, Layout.ROAD_UP]) \
			or source.road_surface_width_m != Layout.ROAD_WIDTH \
			or source.survey_lane_half_width_m != Layout.HALF_WIDTH \
			or source.approach_extension_each_end_m != Layout.APPROACH \
			or source.survey_lane_open_height_m != [Layout.MIN_UP, Layout.MAX_UP]:
		return _fail("Original road, axis, or lane envelope changed")
	if source.upload_pads_enu_m.size() != Layout.PADS.size() or source.check_panels.size() != Layout.CHECKS.size():
		return _fail("Original pads or raised checks missing")
	for i in Layout.PADS.size():
		if not _same(Layout.PADS[i], source.upload_pads_enu_m[i]):
			return _fail("Original pad coordinate changed")
	for i in Layout.CHECKS.size():
		if not _same(Layout.CHECKS[i], source.check_panels[i].center_top_enu_m) \
				or not is_equal_approx(Layout.RISE[i], source.check_panels[i].height_above_road_m):
			return _fail("Original panel coordinate or height changed")
	if source.lane_probes.size() != 16:
		return _fail("Original lane probes missing")
	for row: Dictionary in source.lane_probes:
		if Layout.contains(row.point_enu_m) != row.in_lane:
			return _fail("Original lane boundary failed: " + str(row.id))
	print("GSA_OTA_HIST08_ORIGINAL_LAYOUT_PASS 16")
	quit(0)


func _same(a: Array, b: Array) -> bool:
	return a.size() == 3 and b.size() == 3 and a[0] == b[0] and a[1] == b[1] and is_equal_approx(a[2], b[2])


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
