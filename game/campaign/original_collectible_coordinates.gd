extends RefCounted
## Exact original São Datum coordinate reference from shared gsa-spec
## 8bd859d9f688caadfa2566851f97ef9b100e28ca. Never places a collectible,
## validates world accessibility, changes campaign time or grants a reward.
const Frame := preload("res://science/map_frame.gd")
const PATH := "res://campaign/original_collectible_coordinates.json"
const SHA256 := "91490e4a3ad727b5c0dba9a360ccc5511bfff1ee61fdf15ef9d6250146ed8d60"
const DATUM := "SAO_DATUM_LOCAL_V1"
const ORIGIN := [500000.0, 7400000.0, 100.0]
static var _catalog: Dictionary = {}

static func _data() -> Dictionary:
	if _catalog.is_empty() and FileAccess.file_exists(PATH) and FileAccess.get_sha256(PATH) == SHA256:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary and parsed.get("scope") == "original_collectible_coordinate_reference_not_port_placement" 				and parsed.get("frame", {}).get("datum_id") == DATUM:
			_catalog = parsed
	return _catalog

static func _result(row: Dictionary, id: String) -> Dictionary:
	var enu := PackedFloat64Array(row.position_enu_m)
	return {"id": id, "datum_id": DATUM, "position_enu_m": enu,
		"local_east_up_south_m": Frame.to_local(enu, PackedFloat64Array(ORIGIN)),
		"geopedia_entry_id": row.get("geopedia_entry_id", ""),
		"region": row.get("region", ""),
		"available_in_original_mvp": row.get("available_in_original_mvp", null),
		"reference_reward_coords": int(row.reward_coords)}

static func landmark(id: String) -> Dictionary:
	for row: Dictionary in _data().get("landmarks", []):
		if row.id == id:
			return _result(row, id)
	return {}

static func projection_card(id: String) -> Dictionary:
	for row: Dictionary in _data().get("projection_cards", []):
		if row.id == id:
			return _result(row, id)
	return {}

static func egg(day: Variant, slot: Variant) -> Dictionary:
	# Nonoverflow domain of the original signed-integer expression.
	# The prepared reference is not a live port randomization rule.
	if not day is int or not slot is int or day < 0 or day > 715827881 or slot < 0 or slot > 4:
		return {}
	var candidates: Array = _data().get("golden_eggs", {}).get("candidates", [])
	if candidates.size() != 7:
		return {}
	var index: int = (3 * day + slot) % 7
	var row: Dictionary = candidates[index]
	var result := _result({"position_enu_m": row.position_enu_m, "reward_coords": 10},
		"egg_day_%03d_slot_%02d" % [day, slot])
	result.day_index = day
	result.slot = slot
	result.candidate_index = index
	return result
