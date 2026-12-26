extends SceneTree
const Context = preload("res://science/original_territory_survey_context.gd")
const Zones = preload("res://science/original_territory_zones.gd")
const FIXTURE := "res://science/original_territory_survey_context.json"
const SOURCE_REV := "1f7aa32c804eb4b7e59c6071059f27b480e4560a"
const SOURCE_BLOB := "5541f92d766a5f6a7485dcb22b16a40527af2a10"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var zones: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://science/original_territory_zones_catalog.json"))
	if not data is Dictionary or data.scope != "original_territory_survey_context_reference_only" or data.source.revision != SOURCE_REV or data.source.blob != SOURCE_BLOB or data.components != ["east_m","north_m","up_m"] or data.zones.size() != 13:
		return _fail("Pinned original territory survey context missing")
	var model := Context.new()
	var catalog := Zones.new()
	if not zones is Dictionary or not catalog.configure(zones.zones) or not model.configure(data.zones):
		return _fail("Cannot configure original reference catalog")
	var ordered := catalog.catalog()
	var named := 0
	var nonzero := 0
	for i in data.zones.size():
		var row: Dictionary = data.zones[i]
		if row.zone_id != ordered[i].zone_id:
			return _fail("Metadata zone not in pinned source order")
		var actual: Variant = model.find(row.zone_id)
		if actual != row:
			return _fail("Original territory context differs")
		named += row.benchmark_ids.size()
		var o: Array = row.synthetic_gnss_offset_enu_m
		nonzero += int(o[0] != 0 or o[1] != 0 or o[2] != 0)
		actual.benchmark_ids.append("changed")
		actual.synthetic_gnss_offset_enu_m[0] = 999
		if model.find(row.zone_id) != row:
			return _fail("Detached context mutated original values")
	if named != 14 or nonzero != 3 or model.find("unknown") != null or model.find(null) != null or model.find(123) != null:
		return _fail("Original context references or invalid query changed")
	if model.configure([data.zones[0],data.zones[0]]) or model.configure([{"zone_id":"bad"}]) or model.find(data.zones[0].zone_id) != data.zones[0]:
		return _fail("Invalid config changed existing catalog")
	print("GSA_OTA_ORIGINAL_TERRITORY_SURVEY_CONTEXT_PASS 13 14 3")
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
