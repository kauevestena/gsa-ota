extends SceneTree
const Layout = preload("res://campaign/hist_08_reference_map.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		return _fail("Supply the pinned original Office support.json")
	var crop: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not crop is Dictionary or crop.get("suite") != "hist-08-original-office-crop/0.1.0" \
			or crop.get("mission") != "HIST-08" or crop.get("probes", []).size() != 12:
		return _fail("Wrong original Night of Rain Office support")
	if crop.bounds_east_north_m != [[Layout.WEST, Layout.NORTH - Layout.HALF_WIDTH],
			[Layout.EAST, Layout.NORTH + Layout.HALF_WIDTH]] or crop.road_up_m != Layout.ROAD_UP \
			or crop.elevation_tolerance_m != Layout.OFFICE_UP_TOLERANCE:
		return _fail("Office easting, northing or height limits changed")
	for probe: Dictionary in crop.probes:
		if Layout.contains(probe.point_enu_m) != probe.in_lane \
				or Layout.office_contains(probe.point_enu_m) != probe.in_office_crop:
			return _fail("Lane/Office distinction changed at " + str(probe.id))
	for i in Layout.PADS.size():
		if Layout.office_contains(Layout.PADS[i]) != (i == 1 or i == 2):
			return _fail("Original outer approaches must not count in Office review")
	print("GSA_OTA_HIST08_ORIGINAL_OFFICE_CROP_PASS 12")
	quit(0)


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
