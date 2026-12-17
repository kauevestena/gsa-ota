extends RefCounted
## Prepared HIST-07 grid evidence only. Finite ENU scalars are in metres.
## The caller must provide eligible, already distinct scientific returns.
const WEST := 500630.0
const EAST := 500730.0
const SOUTH := 7401198.0
const NORTH := 7401202.0
const LOW := 105.6 - 0.4
const HIGH := 105.6 + 0.4
const CELL := 2.0
const COLUMNS := 50
const ROWS := 2
const AREA := 400.0
const MIN_PER_CELL := 20
const MIN_COVERED := 90
const MIN_DENSITY := 5.0
const OUTSIDE := Vector2i(-1, -1)


static func finite_position(position: Variant) -> bool:
	if not position is Array or position.size() != 3:
		return false
	for value: Variant in position:
		if not (value is int or value is float) or not is_finite(float(value)):
			return false
	return true


static func cell_at(position: Variant) -> Vector2i:
	if not finite_position(position):
		return OUTSIDE
	var east: float = position[0]
	var north: float = position[1]
	var up: float = position[2]
	if east < WEST or east > EAST or north < SOUTH or north > NORTH or up < LOW or up > HIGH:
		return OUTSIDE
	# The rectangle closes its outer edge; internal boundaries belong to
	# the positive-index cell. Keep ENU in scalar binary64, not Vector3.
	return Vector2i(mini(COLUMNS - 1, floori((east - WEST) / CELL)),
		mini(ROWS - 1, floori((north - SOUTH) / CELL)))


static func review_prepared(positions: Array) -> Dictionary:
	var counts := PackedInt32Array()
	counts.resize(ROWS * COLUMNS)
	for position: Variant in positions:
		if not finite_position(position):
			return {}
		var cell := cell_at(position)
		if cell != OUTSIDE:
			counts[cell.y * COLUMNS + cell.x] += 1
	return review_counts(counts)


# Cells are counted west-to-east, southern row first. Do not count a
# previously rejected or pending observation just to fill a missing cell.
static func review_counts(counts: PackedInt32Array) -> Dictionary:
	if counts.size() != ROWS * COLUMNS:
		return {}
	var count := 0
	var gaps: Array[Vector2i] = []
	for index in counts.size():
		if counts[index] < 0:
			return {}
		count += counts[index]
		if counts[index] < MIN_PER_CELL:
			gaps.append(Vector2i(index % COLUMNS, floori(float(index) / COLUMNS)))
	var covered := counts.size() - gaps.size()
	var density := count / AREA
	return {"count":count, "covered":covered, "mean_density":density, "gaps":gaps,
		"coverage_passed":covered >= MIN_COVERED, "density_passed":density >= MIN_DENSITY}


# Keep first-seen south-to-north raster order in the original 20 m guidance.
# A passing cloud (including a form-only failure outside this helper) does
# not request recollection. Advice does not alter the coverage threshold.
static func recollection_sections(gaps: Array[Vector2i], cloud_passed: bool) -> Array[Vector2i]:
	var sections: Array[Vector2i] = []
	if cloud_passed:
		return sections
	for gap: Vector2i in gaps:
		var start := floori(gap.x * CELL / 20.0) * 20
		var span := Vector2i(start, start + 20)
		if not sections.has(span):
			sections.append(span)
	return sections
