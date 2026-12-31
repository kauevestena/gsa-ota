extends SceneTree
const Layout = preload("res://campaign/hist_09_serra_layout.gd")
const Boundary = preload("res://science/hist09_boundary_pair.gd")
const SITE := "serra_divisa_marco_01"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		return _fail("Supply the pinned shared input and expectation folder")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("inputs.json")))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("expected.json")))
	if not data is Dictionary or not expected is Dictionary or data.get("suite") != "hist-09-raw-to-office/0.1.0" \
			or expected.get("suite") != data.suite or data.get("monument_id") != SITE \
			or data.cases.size() != 5 or expected.cases.size() != 5:
		return _fail("Wrong shared Serra raw-to-Office suite")
	var site: Array = Layout.SITES[0]
	var frozen := var_to_bytes(site)
	for i in 5:
		var incoming: Array = data.cases[i].shots.duplicate(true)
		for raw: Dictionary in incoming:
			raw["monument_id"] = SITE
		var original := var_to_bytes(incoming)
		var actual := Boundary.review_raw(SITE, site[0], [site[1], site[2]], incoming)
		var target: Dictionary = expected.cases[i]
		if data.cases[i].id != target.id or var_to_bytes(site) != frozen or var_to_bytes(incoming) != original \
				or actual.get("resolved") != target.resolved or actual.get("displaced") != target.displaced \
				or not _near(actual.get("repeat_3d_m"), target.repeat_3d_m) \
				or not _near(actual.get("horizontal_offset_m"), target.horizontal_offset_m):
			return _fail("Serra raw-to-Office metrics changed: " + str(target.id))
		if target.mean_enu_m == null:
			if actual.get("mean_enu_m") != null:
				return _fail("One station incorrectly produced an Office mean")
		else:
			var result: Array = actual.get("mean_enu_m", [])
			if result.size() != 3:
				return _fail("Missing three-component Office mean")
			for axis in 3:
				if not _near(result[axis], target.mean_enu_m[axis]):
					return _fail("Wrong Office mean")
	print("GSA_OTA_HIST09_RAW_OFFICE_PASS 5")
	quit(0)


func _near(a: Variant, b: Variant) -> bool:
	if b == null:
		return a == null
	return (a is int or a is float) and absf(float(a) - float(b)) < 0.000001


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
