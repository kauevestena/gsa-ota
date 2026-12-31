extends SceneTree
const Zones = preload("res://science/original_territory_zones.gd")
const FIXTURE := "res://science/original_territory_zones_catalog.json"
const SOURCE_REV := "1f7aa32c804eb4b7e59c6071059f27b480e4560a"
const SOURCE_BLOB := "5541f92d766a5f6a7485dcb22b16a40527af2a10"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	if not data is Dictionary or data.source.revision != SOURCE_REV or data.source.blob != SOURCE_BLOB or data.scope != "original_region_filtered_zone_membership_only":
		return _fail("Pinned territory zone reference missing")
	var model := Zones.new()
	if not model.configure(data.zones) or model.catalog() != data.zones or data.zones.size() != 13 or data.probes.size() != 17:
		return _fail("Original territory catalog differs")
	for probe: Dictionary in data.probes:
		var actual := model.find_zones_containing(probe.region_id,probe.east_m,probe.north_m)
		if _ids(actual) != probe.zone_ids:
			return _fail("Original territory probe differs: "+str(probe))
	var checks := 0
	for row: Dictionary in data.zones:
		var b: Array = row.bounds_enu_m
		var e: float = (b[0]+b[2])*0.5
		var n: float = (b[1]+b[3])*0.5
		for pos: Array in [[b[0],b[1]],[b[2],b[3]],[b[0],b[3]],[b[2],b[1]],[b[0]-.01,n],[b[2]+.01,n],[e,b[1]-.01],[e,b[3]+.01]]:
			var actual := model.find_zones_containing(row.region_id,pos[0],pos[1])
			if _ids(actual).has(row.zone_id) != (checks%8<4):
				return _fail("Centimetre inclusive edge differs: "+str(row.zone_id))
			checks += 1
	if checks != 104 or model.catalog("unknown").size() != 0 or model.find_zones_containing("hills",NAN,7401100).size()!=0 or model.find_zones_containing("hills",501100,INF).size()!=0 or model.find_zones_containing(null,501100,7401100).size()!=0:
		return _fail("Invalid lookup must be empty")
	var planned := model.planning(["serra","hills","serra"])
	var planned_expected: Array[Dictionary] = []
	for row: Dictionary in data.zones:
		if row.region_id in ["hills","serra"]:
			planned_expected.append(row)
	if planned != planned_expected or not model.planning(["serra",123]).is_empty() or not model.planning(null).is_empty():
		return _fail("Planning uses explicit visible regions and original source order")
	planned[0].bounds_enu_m.clear()
	var detached := model.catalog()
	detached[0].bounds_enu_m[0] = 0
	detached[0].zone_id = "changed"
	var matched := model.find_zones_containing("old_center",500320,7400320)
	matched[0].bounds_enu_m.clear()
	if model.catalog() != data.zones or model.configure([data.zones[0],data.zones[0]]) or model.configure([{"zone_id":"bad"}]) or model.catalog()!=data.zones:
		return _fail("Catalog mutation/invalid configuration changed stored rows")
	print("GSA_OTA_ORIGINAL_TERRITORY_ZONES_PASS 13 17 104")
	quit()

func _ids(rows: Array[Dictionary]) -> Array[String]:
	var ids: Array[String] = []
	for row in rows: ids.append(row.zone_id)
	return ids

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
