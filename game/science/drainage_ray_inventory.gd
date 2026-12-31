extends RefCounted
## HIST-02 two-view inventory from accepted camera rays, not map truth.
## An explicit adapter must supply accepted observation custody separately.

const Camera := preload("res://science/camera_kernel.gd")
const MAX_FORWARD_M := 250.0 # Original feature-inventory range, not camera visibility.


static func reconstruct(samples: Array) -> Dictionary:
	var scoped := {}
	for number in range(1, 13):
		scoped["manhole_%02d" % number] = {}
	for sample in samples:
		if not sample is Dictionary or not sample.get("qualified") is bool \
				or not sample.get("feature_id") is String:
			return {"status": "invalid_evidence", "points": {}}
		if not sample.qualified or not scoped.has(sample.feature_id):
			continue
		var sample_id: Variant = sample.get("sample_id")
		if not sample_id is String or sample_id.is_empty() \
				or not Camera._valid_vector(sample.get("origin"), 3) \
				or not Camera._valid_vector(sample.get("direction"), 3):
			return {"status": "invalid_evidence", "points": {}}
		var direction := Camera._unit(PackedFloat64Array(sample.direction))
		if direction.is_empty():
			return {"status": "invalid_evidence", "points": {}}
		var ray := {"origin": PackedFloat64Array(sample.origin), "direction": PackedFloat64Array(sample.direction)}
		var group: Dictionary = scoped[sample.feature_id]
		if group.has(sample_id) and group[sample_id][0] != ray:
			return {"status": "invalid_evidence", "points": {}}
		group[sample_id] = [ray, direction]

	var points := {}
	for feature: String in scoped:
		var group: Dictionary = scoped[feature]
		var ids := group.keys()
		ids.sort() # Deterministic tie order; a repeated image never adds a baseline.
		var best_cosine := INF
		for first: int in ids.size():
			var a: Array = group[ids[first]]
			for second in range(first + 1, ids.size()):
				var b: Array = group[ids[second]]
				var cosine := absf(clampf(Camera._dot(a[1], b[1]), -1.0, 1.0))
				if cosine >= best_cosine:
					continue
				var solve := Camera.triangulate(a[0], b[0], MAX_FORWARD_M)
				if solve.has("enu_m"):
					points[feature] = {"enu_m": solve.enu_m, "sample_ids": [ids[first], ids[second]]}
					best_cosine = cosine
	return {"status": "ok", "points": points}
