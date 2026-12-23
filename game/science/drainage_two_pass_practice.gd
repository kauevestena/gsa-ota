extends RefCounted
## Isolated rehearsal using original HIST-02 layout and the shared two-view kernel.
## Prepared clear/rejected frames are explicit teaching samples. No weather, career, wallet or save APIs.
const Camera := preload("res://science/camera_kernel.gd")
const Inventory := preload("res://science/drainage_ray_inventory.gd")
const K := {"width": 1280, "height": 720, "fx": 640.0, "fy": 640.0, "cx": 640.0, "cy": 360.0}
const BIAS := [0.30, -0.20, 0.10]
const MAX_PHOTOS := 96 # Rehearsal-only memory bound; reset practice to start again.

var _targets: Dictionary = {}
var _offsets: Array = []
var _pending: Array = []
var _protected: Array = []
var _sequence := 0
var _revision := 0
var _review_revision := -1
var _last_points: Dictionary = {}
var _last_selection: Dictionary = {}


func configure(layout: Dictionary, passes: Dictionary) -> bool:
	if not _targets.is_empty() or not layout.get("targets") is Array or not passes.get("visits") is Array:
		return false
	if layout.targets.size() != 12 or passes.visits.size() != 2:
		return false
	var targets := {}
	var offsets: Array = []
	for i in range(12):
		var item: Variant = layout.targets[i]
		var id := "manhole_%02d" % (i + 1)
		if not item is Dictionary or item.get("id") != id or not Camera._valid_vector(item.get("position_enu_m"), 3):
			return false
		targets[id] = item.position_enu_m.duplicate()
	for i in 2:
		var visit: Variant = passes.visits[i]
		var expected := [-1.5 if i == 0 else 1.5, -5.0, 0.0]
		if not visit is Dictionary or not Camera._valid_vector(visit.get("platform_offset_enu_m"), 3):
			return false
		var offset: Array = visit.platform_offset_enu_m
		for axis in 3:
			if not is_equal_approx(float(offset[axis]), float(expected[axis])):
				return false
		offsets.append(offset.duplicate())
	_targets = targets
	_offsets = offsets
	return true


func capture(feature_id: String, station: int, qualified := true) -> bool:
	if not _targets.has(feature_id) or station < 0 or station >= _offsets.size() or _sequence >= MAX_PHOTOS:
		return false
	if not qualified:
		_sequence += 1
		_pending.append({"sample_id": "rehearsal-%03d" % _sequence, "feature_id": feature_id,
			"qualified": false, "station": station})
		return true
	var target: Array = _targets[feature_id]
	var offset: Array = _offsets[station]
	var yaw := atan2(-float(offset[1]), -float(offset[0]))
	var co := cos(yaw)
	var si := sin(yaw)
	var east := -float(offset[0])
	var north := -float(offset[1])
	# Map truth supplies only the simulated projected pixel. The inventory gets
	# just its back-projected direction and the independently biased estimated pose.
	var projection := Camera.project(K, [east * si - north * co, 1.4, east * co + north * si])
	if not projection.has("pixel"):
		return false
	var ray := Camera.ray(K, projection.pixel)
	if not ray.has("direction"):
		return false
	var look: Array = ray.direction
	_sequence += 1
	_pending.append({"sample_id": "rehearsal-%03d" % _sequence, "feature_id": feature_id,
		"qualified": true,
		"origin": [target[0] + offset[0] + BIAS[0], target[1] + offset[1] + BIAS[1],
			target[2] + offset[2] + 1.4 + BIAS[2]],
		"direction": [co * look[2] + si * look[0], si * look[2] - co * look[0], -look[1]],
		"station": station})
	return true


func offload() -> int:
	var moved := _pending.size()
	if moved == 0:
		return 0
	_protected.append_array(_pending)
	_pending.clear()
	_revision += 1
	return moved


func review(recipe := "all") -> Dictionary:
	if recipe not in ["all", "prune-rejected"]:
		return {"status": "invalid_recipe", "protected_revision": _revision, "points": {}}
	# Review original immutable identities; the rejection verdict is a prepared
	# teaching input, not inferred from the geometric reconstruction.
	var valid: Array = []
	for sample: Dictionary in _protected:
		if sample.qualified:
			valid.append(sample)
	var selected: Array = valid if recipe == "prune-rejected" and not valid.is_empty() else _protected
	var result := Inventory.reconstruct(selected)
	if result.status != "ok":
		return {"status": result.status, "protected_revision": _revision, "points": {}}
	_last_points = result.points.duplicate(true)
	_review_revision = _revision
	var selected_ids: Array[String] = []
	for sample: Dictionary in selected:
		selected_ids.append(sample.sample_id)
	var fraction: Variant = float(valid.size()) / selected.size() if not selected.is_empty() else null
	_last_selection = {"recipe": recipe, "selected_ids": selected_ids, "valid_count": valid.size(),
		"fraction": fraction, "fraction_passed": fraction != null and fraction + 1e-12 >= 0.80 if fraction != null else null}
	return {"status": "ok", "protected_revision": _review_revision, "points": _last_points.duplicate(true),
		"selection": _last_selection.duplicate(true)}


func target_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _targets:
		ids.append(id)
	return ids


func snapshot() -> Dictionary:
	var photographed := {}
	var rows := {}
	for id: String in _targets:
		rows[id] = {"pending": [0, 0], "protected": [0, 0]}
	for sample: Dictionary in _pending:
		photographed[sample.feature_id] = true
		rows[sample.feature_id].pending[sample.station] += 1
	for sample: Dictionary in _protected:
		photographed[sample.feature_id] = true
		rows[sample.feature_id].protected[sample.station] += 1
	for id: String in rows:
		rows[id]["last_review_resolved"] = _last_points.has(id)
	return {"photographed": photographed.size(), "pending": _pending.size(),
		"protected": _protected.size(), "reviewed": _review_revision >= 0,
		"review_current": _review_revision == _revision, "resolved_at_review": _last_points.size(),
		"rows": rows, "remaining_capacity": MAX_PHOTOS - _sequence, "selection": _last_selection.duplicate(true)}


func reset() -> void:
	_pending.clear()
	_protected.clear()
	_sequence = 0
	_revision = 0
	_review_revision = -1
	_last_points.clear()
	_last_selection.clear()
