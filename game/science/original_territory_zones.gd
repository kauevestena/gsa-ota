extends RefCounted
## Original region-filtered inclusive bounds only. Absolute ENU coordinates
## are double scalar values: Vector2/Vector3 can lose centimetres here.
## This catalog never places zones or triggers encounters in the Godot map.
var _zones: Array[Dictionary] = []

static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _id(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()

func configure(rows: Variant) -> bool:
	if not rows is Array:
		return false
	var next: Array[Dictionary] = []
	var seen := {}
	for row: Variant in rows:
		if not row is Dictionary:
			return false
		var zone: Variant = row.get("zone_id")
		var region: Variant = row.get("region_id")
		var faction: Variant = row.get("faction_id")
		var bounds: Variant = row.get("bounds_enu_m")
		if not _id(zone) or not _id(region) or not _id(faction) or seen.has(zone) or not bounds is Array or bounds.size() != 4:
			return false
		for value: Variant in bounds:
			if not _finite(value):
				return false
		if bounds[0] > bounds[2] or bounds[1] > bounds[3]:
			return false
		next.append({"zone_id":zone,"region_id":region,"faction_id":faction,"bounds_enu_m":bounds.duplicate()})
		seen[zone] = true
	_zones = next
	return true

func catalog(region: Variant = null) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if region != null and not _id(region):
		return results
	for row: Dictionary in _zones:
		if region == null or row.region_id == region:
			results.append(row.duplicate(true))
	return results

## Source ordering is retained independently of the supplied visible-region
## order. This is a planning projection, not a permission decision.
func planning(visible: Variant) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if not visible is Array:
		return results
	var admitted := {}
	for region: Variant in visible:
		if not _id(region):
			return results
		admitted[region] = true
	for row: Dictionary in _zones:
		if admitted.has(row.region_id):
			results.append(row.duplicate(true))
	return results

func find_zones_containing(region: Variant, east: Variant, north: Variant) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if not _id(region) or not _finite(east) or not _finite(north):
		return results
	for row: Dictionary in _zones:
		if row.region_id != region:
			continue
		var b: Array = row.bounds_enu_m
		if east >= b[0] and east <= b[2] and north >= b[1] and north <= b[3]:
			results.append(row.duplicate(true))
	return results
