extends RefCounted
## Original HIST-08 Office recipe on an already georeferenced raw snapshot.
## No capture, custody, road acceptance or settlement is performed here.

const RADIUS_SQUARED := 0.45 * 0.45 + 1e-12
const MIN_INTENSITY_F32 := 0.23999999463558197
const GRID_LIMIT := 1099511627776.0
const COMPACT_NEIGHBORS := [
	Vector3i(-1, -1, -1),
	Vector3i(-1, -1, 0),
	Vector3i(-1, -1, 1),
	Vector3i(-1, 0, -1),
	Vector3i(-1, 0, 0),
	Vector3i(-1, 0, 1),
	Vector3i(-1, 1, -1),
	Vector3i(-1, 1, 0),
	Vector3i(-1, 1, 1),
	Vector3i(0, -1, -1),
	Vector3i(0, -1, 0),
	Vector3i(0, -1, 1),
	Vector3i(0, 0, -1),
	Vector3i(0, 0, 1),
	Vector3i(0, 1, -1),
	Vector3i(0, 1, 0),
	Vector3i(0, 1, 1),
	Vector3i(1, -1, -1),
	Vector3i(1, -1, 0),
	Vector3i(1, -1, 1),
	Vector3i(1, 0, -1),
	Vector3i(1, 0, 0),
	Vector3i(1, 0, 1),
	Vector3i(1, 1, -1),
	Vector3i(1, 1, 0),
	Vector3i(1, 1, 1),
]


static func review(raw: Array, low: Array, high: Array, filtered: bool) -> Dictionary:
	if not _enu(low) or not _enu(high):
		return {}
	for axis in 3:
		if low[axis] > high[axis]:
			return {}
	return _review(raw, filtered, func(p: Array) -> bool:
		return (p[0] >= low[0] and p[0] <= high[0] and p[1] >= low[1] and p[1] <= high[1]
				and p[2] >= low[2] and p[2] <= high[2]))


static func review_original(raw: Array, filtered: bool) -> Dictionary:
	return _review(raw, filtered, preload("res://campaign/hist_08_reference_map.gd").office_contains)


static func _review(raw: Array, filtered: bool, inside: Callable) -> Dictionary:
	var seen := {}
	var intensities := PackedFloat32Array()
	intensities.resize(raw.size())
	for index in raw.size():
		var item: Variant = raw[index]
		if not item is Dictionary:
			return {}
		var id: Variant = item.get("id")
		var intensity: Variant = item.get("intensity")
		if not (id is String and not id.is_empty()) or seen.has(id) \
				or not _enu(item.get("position_enu_m")) or not _finite(intensity):
			return {}
		seen[id] = true
		intensities[index] = intensity
		if not is_finite(intensities[index]):
			return {}

	return _evaluate(raw, intensities, filtered, inside, false)


# Only the cumulative Office evaluator uses this internal path, after
# validating every record and requiring intensity in [0, 1]. Rows keep
# their individual index even when scientific IDs repeat.
static func _review_validated_original(raw: Array, filtered: bool) -> Dictionary:
	var intensities := PackedFloat32Array()
	if filtered:
		intensities.resize(raw.size())
		for index in raw.size():
			intensities[index] = raw[index]["intensity"]
	return _evaluate(raw, intensities, filtered,
		preload("res://campaign/hist_08_reference_map.gd").office_contains, true)


static func _evaluate(raw: Array, intensities: PackedFloat32Array, filtered: bool,
		inside: Callable, indexed: bool) -> Dictionary:

	var keys: Array = []
	var grid := {}
	var xs := PackedFloat64Array()
	var ys := PackedFloat64Array()
	var zs := PackedFloat64Array()
	if filtered:
		# Use scalar double coordinate storage; Vector3 would round ENU.
		xs.resize(raw.size())
		ys.resize(raw.size())
		zs.resize(raw.size())
		for index in raw.size():
			var p: Array = raw[index]["position_enu_m"]
			xs[index] = float(p[0])
			ys[index] = float(p[1])
			zs[index] = float(p[2])
		var width := sqrt(RADIUS_SQUARED) * 1.001
		if not _fill_grid(xs, ys, zs, width, true, keys, grid):
			# Unusual coordinates still use the previous full-width keys.
			# Never mix key types across neighboring cells.
			keys.clear()
			grid.clear()
			if not _fill_grid(xs, ys, zs, width, false, keys, grid):
				keys.clear()
				grid.clear()

	var retained: Array = Array([], TYPE_INT if indexed else TYPE_STRING, &"", null)
	var derived: Array = Array([], TYPE_INT if indexed else TYPE_STRING, &"", null)
	for index in raw.size():
		if filtered and (intensities[index] < MIN_INTENSITY_F32 or not _supported(xs, ys, zs, index, keys, grid)):
			continue
		var id: Variant = index if indexed else raw[index]["id"]
		retained.append(id)
		var p: Array = raw[index]["position_enu_m"]
		if inside.call(p):
			derived.append(id)
	var result := {"input_count": raw.size(), "removed_by_recipe": raw.size() - retained.size()}
	if indexed:
		result["retained_indices"] = retained
		result["derived_indices"] = derived
	else:
		result["retained_ids"] = retained
		result["derived_ids"] = derived
	return result


static func _fill_grid(xs: PackedFloat64Array, ys: PackedFloat64Array, zs: PackedFloat64Array, width: float, compact: bool, keys: Array, grid: Dictionary) -> bool:
	# Reserve neighboring indices on both ends of the signed vector.
	var limit := 2147483646.0 if compact else GRID_LIMIT
	for index in xs.size():
		var east := xs[index] / width
		var north := ys[index] / width
		var up := zs[index] / width
		if absf(east) >= limit or absf(north) >= limit or absf(up) >= limit:
			return false
		var x := floori(east)
		var y := floori(north)
		var z := floori(up)
		var key: Variant = Vector3i(x, y, z) if compact else [x, y, z]
		keys.append(key)
		if not grid.has(key):
			grid[key] = []
		grid[key].append(index)
	return true


static func _supported(xs: PackedFloat64Array, ys: PackedFloat64Array, zs: PackedFloat64Array,
		index: int, keys: Array, grid: Dictionary) -> bool:
	var px := xs[index]
	var py := ys[index]
	var pz := zs[index]
	var count := 0
	if keys.is_empty():
		for other in xs.size():
			if other == index:
				continue
			var dx := px - xs[other]
			var dy := py - ys[other]
			var dz := pz - zs[other]
			if dx * dx + dy * dy + dz * dz <= RADIUS_SQUARED:
				count += 1
				if count == 2:
					return true
		return false
	var cell: Variant = keys[index]
	# Dense pavement usually has enough neighbors in this bucket; no
	# need to allocate lookups for adjacent cells until it falls short.
	# A cell is not a distance test, and dim raw returns still count.
	for other: int in grid[cell]:
		if other == index:
			continue
		var dx := px - xs[other]
		var dy := py - ys[other]
		var dz := pz - zs[other]
		if dx * dx + dy * dy + dz * dz <= RADIUS_SQUARED:
			count += 1
			if count == 2:
				return true
	if cell is Vector3i:
		var compact_cell: Vector3i = cell
		for delta: Vector3i in COMPACT_NEIGHBORS:
			var bucket: Variant = grid.get(compact_cell + delta)
			if bucket == null:
				continue
			for other: int in bucket:
				var dx := px - xs[other]
				var dy := py - ys[other]
				var dz := pz - zs[other]
				if dx * dx + dy * dy + dz * dz <= RADIUS_SQUARED:
					count += 1
					if count == 2:
						return true
		return false
	var e: int = cell[0]
	var n: int = cell[1]
	var z: int = cell[2]
	for east in range(e - 1, e + 2):
		for north in range(n - 1, n + 2):
			for up in range(z - 1, z + 2):
				if east == e and north == n and up == z:
					continue
				var neighbor := [east, north, up]
				var bucket: Variant = grid.get(neighbor)
				if bucket == null:
					continue
				for other: int in bucket:
					# Brightness and crop do not restrict raw neighbors.
					var dx := px - xs[other]
					var dy := py - ys[other]
					var dz := pz - zs[other]
					if dx * dx + dy * dy + dz * dz <= RADIUS_SQUARED:
						count += 1
						if count == 2:
							return true
	return false


static func _within(a: Array, b: Array) -> bool:
	# Godot Vector3 stores float32 in this build; ENU coordinates need scalar doubles.
	var x: float = float(a[0]) - float(b[0])
	var y: float = float(a[1]) - float(b[1])
	var z: float = float(a[2]) - float(b[2])
	return x * x + y * y + z * z <= RADIUS_SQUARED


static func _enu(value: Variant) -> bool:
	return value is Array and value.size() == 3 and _finite(value[0]) and _finite(value[1]) and _finite(value[2])


static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
