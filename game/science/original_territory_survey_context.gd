extends RefCounted
## Detached fictional source metadata. It does not alter survey observations,
## positions, permissions, or active encounters.
var _context := {}

static func _id(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()

static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func configure(rows: Variant) -> bool:
	if not rows is Array:
		return false
	var next := {}
	for row: Variant in rows:
		if not row is Dictionary:
			return false
		var id: Variant = row.get("zone_id")
		var names: Variant = row.get("benchmark_ids")
		var offset: Variant = row.get("synthetic_gnss_offset_enu_m")
		if not _id(id) or next.has(id) or not names is Array or not offset is Array or offset.size() != 3:
			return false
		var seen := {}
		for name: Variant in names:
			if not _id(name) or seen.has(name):
				return false
			seen[name] = true
		for component: Variant in offset:
			if not _finite(component):
				return false
		next[id] = {"zone_id":id, "benchmark_ids":names.duplicate(), "synthetic_gnss_offset_enu_m":offset.duplicate()}
	_context = next
	return true

func find(zone_id: Variant) -> Variant:
	if not _id(zone_id) or not _context.has(zone_id):
		return null
	return _context[zone_id].duplicate(true)
