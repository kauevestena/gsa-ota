extends RefCounted
## Original prepared corridor height metrics. Inputs are ordered, eligible Office returns.
## Keep ENU and timestamps in scalar binary64, not Godot's Vector3.

const ROAD_UP := 99.575
const PANELS := [
	[500270.0, 7401360.0, ROAD_UP + .04],
	[500320.0, 7401410.0, ROAD_UP + .08],
	[500270.0, 7401460.0, ROAD_UP + .12],
	[500220.0, 7401410.0, ROAD_UP + .06],
]
const MAX_EXACT_INT := 9007199254740991
const ABS_LIMIT := .20
const REL_LIMIT := .10
const EPS := 1e-12


static func review(samples: Array) -> Dictionary:
	return review_panels(samples, PANELS, ROAD_UP)


static func review_panels(samples: Array, panels: Array, nominal_up: float) -> Dictionary:
	var ids := {}
	var keys := {}
	var unique: Array[Dictionary] = []
	for p: Variant in samples:
		if not _valid(p):
			return {}
		var id := int(p.id)
		if ids.has(id):
			continue
		ids[id] = true
		var key := [_round_even(p.time_s * 1e9), _round_even(p.east * 1e5),
			_round_even(p.north * 1e5), _round_even(p.up * 1e5), int(p.return_number)]
		if not keys.has(key):
			keys[key] = true
			unique.append(p)
	var plane_counts: Array[int] = []
	var estimates: Array = []
	var absolute := "passed"
	for ref: Array in panels:
		var hits: int = 0
		var square_sum := 0.0
		for p in unique:
			if _inside(p, ref, nominal_up):
				var residual: float = p.up - ref[2]
				square_sum += residual * residual
				hits += 1
		plane_counts.append(hits)
		if hits == 0 or sqrt(square_sum / hits) > ABS_LIMIT + EPS:
			absolute = "failed"
		# Relative estimates use only ID deduplication within each panel.
		var panel_ids := {}
		var up_sum := 0.0
		for p: Dictionary in samples:
			if _inside(p, ref, nominal_up) and not panel_ids.has(int(p.id)):
				panel_ids[int(p.id)] = true
				up_sum += p.up
		estimates.append(up_sum / panel_ids.size() if panel_ids.size() >= 5 else null)
	var out := {"plane_counts":plane_counts, "absolute":absolute, "relative":"insufficient_data",
		"relative_pair_count":0, "relative_rmse_m":null}
	var square_sum := 0.0
	for i in range(panels.size() - 1):
		if estimates[i] == null or estimates[i + 1] == null:
			return out
		var residual: float = (estimates[i + 1] - estimates[i]) - (panels[i + 1][2] - panels[i][2])
		square_sum += residual * residual
		out.relative_pair_count += 1
	out.relative_rmse_m = sqrt(square_sum / out.relative_pair_count)
	out.relative = "passed" if out.relative_rmse_m <= REL_LIMIT + EPS else "failed"
	return out


static func _inside(p: Dictionary, ref: Array, nominal_up: float) -> bool:
	return p.east >= ref[0] - .8 and p.east <= ref[0] + .8 \
		and p.north >= ref[1] - .8 and p.north <= ref[1] + .8 \
		and p.up >= nominal_up - .4 and p.up <= nominal_up + .4


static func _valid(p: Variant) -> bool:
	if not p is Dictionary:
		return false
	for field: String in ["id", "east", "north", "up", "time_s", "return_number"]:
		var val: Variant = p.get(field)
		if not (val is int or val is float) or not is_finite(val):
			return false
	return p.id >= 0 and p.id <= MAX_EXACT_INT and floor(p.id) == p.id \
		and p.return_number >= 1 and p.return_number <= 1000000000 and floor(p.return_number) == p.return_number \
		and abs(p.time_s) * 1e9 <= MAX_EXACT_INT and abs(p.east) * 1e5 <= MAX_EXACT_INT \
		and abs(p.north) * 1e5 <= MAX_EXACT_INT and abs(p.up) * 1e5 <= MAX_EXACT_INT


static func _round_even(value: float) -> int:
	var lower := floori(value)
	var remainder := value - float(lower)
	return lower + int(remainder > .5 or (remainder == .5 and posmod(lower, 2) != 0))
