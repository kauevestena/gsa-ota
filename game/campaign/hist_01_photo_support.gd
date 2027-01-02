extends RefCounted
## Provisional acquisition geometry only. This code knows the authored
## scene, not image validity, exposure, privacy, or an estimator's inputs.

const Optics := preload("res://science/camera_kernel.gd")
const PROFILE := "ota-commerce-south-strip-v1"
const CELL_M := 2.0
const COLS := 4
const MAX_FORWARD_M := 100.0
const FACADE_VISIBILITY_PROFILE := "ota-south-wall-five-ray-v1"
const MIN_CLEAR_FACADE_RAYS := 3
const VIEW_BAND_M := 10.0
const VIEW_BAND_PADDING_M := 9.0
const MAX_VIEW_BANDS := 32

var _faces: Array[Dictionary] = []
var _cell_owners: Dictionary[String, String] = {}
var _boxes: Array[Dictionary] = []
# Packed row IDs preserve the authored blocker order. The broad-phase
# AABB lookup does not need to open a dictionary for every candidate.
var _box_bounds: Array[AABB] = []
var _ordered_rows := PackedInt32Array()
var _bands: Dictionary[int, PackedInt32Array] = {}
# One exact live stationary-retake geometry witness. Raw images,
# eligibility and identity are never cached here.
var _retake_pose := Transform3D.IDENTITY
var _retake_lens: Dictionary = {}
var _retake_seen := false
var _retake_facts: Dictionary = {}
# Dynamic opaque render bounds are an exposure-time snapshot, separate
# from the static broad-phase bands and wall ownership exemptions.
var _dynamic_bounds: Array[AABB] = []
var _dynamic_names: Array[String] = []


static func valid_dynamic_blockers(snapshot: Variant) -> bool:
	if not snapshot is Array or snapshot.size() > 64:
		return false
	var names: Array[String] = []
	for row in snapshot:
		if not row is Dictionary or row.size() != 2 or not row.get("bounds") is AABB or not row.get("id") is String:
			return false
		var b: AABB = row.bounds
		var id: String = row.id
		if id.is_empty() or id.length() > 256 or id in names or not b.position.is_finite() or not b.size.is_finite() \
				or b.size.x <= 0.0 or b.size.y <= 0.0 or b.size.z <= 0.0:
			return false
		names.append(id)
	return true


func dynamic_blocker_snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in _dynamic_bounds.size():
		result.append({"id":_dynamic_names[i],"bounds":_dynamic_bounds[i]})
	return result


func set_dynamic_blockers(snapshot: Array) -> bool:
	if not valid_dynamic_blockers(snapshot):
		return false
	var bounds: Array[AABB] = []
	var names: Array[String] = []
	for row: Dictionary in snapshot:
		bounds.append(row.bounds)
		names.append(row.id)
	if bounds != _dynamic_bounds or names != _dynamic_names:
		_dynamic_bounds = bounds
		_dynamic_names = names
		_clear_live_retake()
	return true



func add_rendered_wall(frontage: String, wall: AABB, sidewalk_top_y: float) -> void:
	_clear_live_retake()
	var base_y := maxf(wall.position.y, sidewalk_top_y)
	if wall.size.x < CELL_M * COLS or wall.end.y - base_y < CELL_M or wall.size.z <= 0.0:
		return
	var west := wall.get_center().x - CELL_M * COLS * 0.5
	var south := wall.end.z
	var support_cells: Array[Dictionary] = []
	for column in range(COLS):
		var id := "%s/%s/%d" % [PROFILE, frontage, column]
		_cell_owners[id] = frontage
		var left := west + column * CELL_M
		var center := Vector3(left + CELL_M * 0.5, base_y + CELL_M * 0.5, south)
		var corners := PackedVector3Array([
			Vector3(left, base_y, south), Vector3(left + CELL_M, base_y, south),
			Vector3(left, base_y + CELL_M, south), Vector3(left + CELL_M, base_y + CELL_M, south)])
		var inset := PackedVector3Array()
		for corner: Vector3 in corners:
			inset.append(center.lerp(corner, 0.9))
		support_cells.append({"id": id, "center": center, "corners": corners, "inset": inset})
	var mid := wall.get_center()
	mid.z = wall.end.z
	var delta := wall.size * 0.325
	var samples := PackedVector3Array([mid, mid + Vector3(-delta.x, -delta.y, 0),
		mid + Vector3(-delta.x, delta.y, 0), mid + Vector3(delta.x, -delta.y, 0),
		mid + Vector3(delta.x, delta.y, 0)])
	_faces.append({
		"id": frontage, "west": west, "base_y": base_y, "south_z": south, "wall": wall,
		"support_cells": support_cells, "visibility_samples": samples,
	})


func add_rendered_box(bounds: AABB, owner: String, name: String, semantic_owner: String = "") -> void:
	_clear_live_retake()
	_ordered_rows.append(_box_bounds.size())
	_box_bounds.append(bounds)
	_boxes.append({"bounds": bounds, "owner": owner, "name": name,
		"semantic_owner": owner if semantic_owner.is_empty() else semantic_owner})
	_bands.clear()


func _clear_live_retake() -> void:
	_retake_seen = false
	_retake_lens.clear()
	_retake_facts.clear()


func live_capture_geometry(capture_id: String, pose: Transform3D, k: Dictionary) -> Dictionary:
	# Only promote a repeated exact input. A sequence of distinct shots
	# should not clone geometry or serialize the lens merely to miss a cache.
	var repeats := _retake_seen and pose == _retake_pose and k == _retake_lens \
		and var_to_bytes(k) == var_to_bytes(_retake_lens)
	if repeats and not _retake_facts.is_empty():
		var result := _retake_facts.duplicate(true)
		result.capture_id = capture_id
		return result
	# Both independent geometry products use the same optics and view.
	# Validate/prepare their immutable inputs once per actual capture.
	var valid := Optics._valid_intrinsics(k)
	var inverse := pose.affine_inverse()
	var pinhole := _pinhole_coefficients(k) if valid else PackedFloat64Array()
	var facts := _receipt_geometry(capture_id, pose.origin, inverse, k, pinhole, valid)
	facts["facade_visibility_profile"] = FACADE_VISIBILITY_PROFILE
	var visible: Array[Dictionary] = []
	if valid:
		visible = _visible_geometry(pose.origin, inverse, k, pinhole)
	facts["simulated_visible_facades"] = visible
	if repeats:
		# Publish no aliases to the retained geometry.
		_retake_facts = facts.duplicate(true)
	else:
		_retake_facts.clear()
		# Preserve an already detached equivalent lens across poses.
		# Exact serialized equality is still required before reuse.
		if not _retake_seen or k != _retake_lens:
			_retake_lens = k.duplicate(true)
		_retake_seen = true
		_retake_pose = pose
	return facts


func surface_count() -> int:
	return _faces.size()


func receipt(capture_id: String, optic_pose: Transform3D, k: Dictionary) -> Dictionary:
	var valid := Optics._valid_intrinsics(k)
	var pinhole := _pinhole_coefficients(k) if valid else PackedFloat64Array()
	return _receipt_geometry(capture_id, optic_pose.origin, optic_pose.affine_inverse(), k, pinhole, valid)


func _receipt_geometry(capture_id: String, from: Vector3, inverse: Transform3D, k: Dictionary,
		pinhole: PackedFloat64Array, valid: bool) -> Dictionary:
	var candidates: Array[String] = []
	var pixel_size: Dictionary = {}
	if valid:
		for face: Dictionary in _faces:
			var south: float = face.south_z
			if from.z <= south:
				continue
			for cell: Dictionary in face.support_cells:
				var center: Vector3 = cell.center
				if _review_pixel(inverse * center, k, pinhole).x < 0.0:
					continue
				var corners: PackedVector3Array = cell.corners
				var inset: PackedVector3Array = cell.inset
				# A blocked center is common for masked-off walls. Keep
				# that cheap exit before building the shared corner set.
				if not first_blocker(from, center, face.id).is_empty():
					continue
				var possible := _cell_occluders(from, center, inset, face.id)
				var clear := true
				var min_pixel := Vector2(INF, INF)
				var max_pixel := Vector2(-INF, -INF)
				for corner in corners.size():
					# Full corners must project into the frame. An inset ray tests
					# opaque scene occlusion without sampling a shared cell edge.
					var pixel := _review_pixel(inverse * corners[corner], k, pinhole)
					if not clear or pixel.x < 0.0 \
							or _cell_blocked(from, inset[corner], possible):
						clear = false
						break
					min_pixel = min_pixel.min(pixel)
					max_pixel = max_pixel.max(pixel)
				if clear:
					var id: String = cell.id
					candidates.append(id)
					var span := max_pixel - min_pixel
					pixel_size[id] = minf(span.x, span.y)
	return {
		"capture_id": capture_id, "support_profile": PROFILE, "cell_size_m": CELL_M,
		"candidate_cell_ids": candidates, "projected_min_side_px": pixel_size,
		"photo_validity": "not_evaluated",
		"quality_eligible_cell_ids": [],
	}


# Share one conservative occluder set across the four inset corner rays.
# Include the center reference in the envelope. Test each segment with the original padded AABB and exact ray.
func _cell_occluders(from: Vector3, center: Vector3, inset: PackedVector3Array, target: String) -> PackedInt32Array:
	var broad := AABB(from, Vector3.ZERO).expand(center)
	for point: Vector3 in inset:
		broad = broad.expand(point)
	broad = broad.grow(0.003)
	var possible := PackedInt32Array()
	for index in _boxes_for_ray(broad):
		if _box_bounds[index].intersects(broad) and _boxes[index].owner != target:
			possible.append(index)
	# Negative indexes refer only to the detached dynamic snapshot.
	for i in _dynamic_bounds.size():
		if _dynamic_bounds[i].intersects(broad):
			possible.append(-i - 1)
	return possible


func _cell_blocked(from: Vector3, to: Vector3, possible: PackedInt32Array) -> bool:
	var individual := AABB(from, Vector3.ZERO).expand(to).grow(0.001)
	for index in possible:
		var box := _dynamic_bounds[-index - 1] if index < 0 else _box_bounds[index]
		if box.intersects(individual) and box.intersects_segment(from, to) != null:
			return true
	return false

## Only already-captured, current-profile receipts are supplied by the live roll.
## Derive frontage groups from known cell IDs, not from intended target metadata.
func summarize_receipts(receipts: Array[Dictionary]) -> Dictionary:
	var cells: Dictionary = {}
	var frontages: Dictionary = {}
	for receipt: Dictionary in receipts:
		if receipt.get("support_profile") != PROFILE:
			continue
		for id: String in receipt.candidate_cell_ids:
			if _cell_owners.has(id):
				cells[id] = true
				frontages[_cell_owners[id]] = true
	var cell_ids := cells.keys()
	var frontage_ids := frontages.keys()
	cell_ids.sort()
	frontage_ids.sort()
	return {"candidate_cell_ids": cell_ids, "frontages_with_candidates": frontage_ids}


## Independent from the lower-strip support grid. Reads simulated identities
## from the visible south wall, not from intended target metadata or RGB.
func visible_facades(optic_pose: Transform3D, k: Dictionary) -> Array[Dictionary]:
	if not Optics._valid_intrinsics(k):
		return []
	return _visible_geometry(optic_pose.origin, optic_pose.affine_inverse(), k, _pinhole_coefficients(k))


func _visible_geometry(from: Vector3, inverse: Transform3D, k: Dictionary,
		pinhole: PackedFloat64Array) -> Array[Dictionary]:
	var visible: Array[Dictionary] = []
	for face: Dictionary in _faces:
		var samples: PackedVector3Array = face.visibility_samples
		var mid := samples[0]
		if from.z <= mid.z:
			continue
		var center_px := _review_pixel(inverse * mid, k, pinhole)
		if center_px.x < 0.0:
			continue
		# Center projection is already verified. Group only visible rays,
		# retaining the exact original segment and semantic exemptions.
		var targets := PackedVector3Array([mid])
		var broad := AABB(from, Vector3.ZERO).expand(mid)
		for index in range(1, samples.size()):
			var target := samples[index]
			if _review_pixel(inverse * target, k, pinhole).x >= 0.0:
				targets.append(target)
				broad = broad.expand(target)
		if targets.size() < MIN_CLEAR_FACADE_RAYS:
			continue
		broad = broad.grow(0.003)
		var possible := PackedInt32Array()
		for index in _boxes_for_ray(broad):
			if _box_bounds[index].intersects(broad) and _boxes[index].semantic_owner != face.id:
				possible.append(index)
		for i in _dynamic_bounds.size():
			if _dynamic_bounds[i].intersects(broad):
				possible.append(-i - 1)
		var clear := 0
		for target in targets:
			if not _cell_blocked(from, target, possible):
				clear += 1
		if clear >= MIN_CLEAR_FACADE_RAYS:
			visible.append({"id": face.id, "center_px": center_px, "clear_rays": clear})
	return visible


func first_blocker(from: Vector3, to: Vector3, target: String, semantic: bool = false) -> String:
	var ray_bounds := AABB(from, Vector3.ZERO).expand(to).grow(0.001)
	var owner_key := "semantic_owner" if semantic else "owner"
	for index in _boxes_for_ray(ray_bounds):
		var bounds := _box_bounds[index]
		if not bounds.intersects(ray_bounds):
			continue
		var box := _boxes[index]
		if box[owner_key] != target and bounds.intersects_segment(from, to) != null:
			return box.name
	for i in _dynamic_bounds.size():
		var bounds := _dynamic_bounds[i]
		if bounds.intersects(ray_bounds) and bounds.intersects_segment(from, to) != null:
			return _dynamic_names[i]
	return ""


# Each band is an order-preserving superset of every ray inside that
# padded x interval. Wide rays retain the full list. Exact overlap, owner
# exemptions and segment intersection are still checked at the call site.
func _boxes_for_ray(ray_bounds: AABB) -> PackedInt32Array:
	var cell := floori(ray_bounds.get_center().x / VIEW_BAND_M)
	var left := float(cell) * VIEW_BAND_M - VIEW_BAND_PADDING_M
	var right := left + VIEW_BAND_M + 2.0 * VIEW_BAND_PADDING_M
	if ray_bounds.position.x < left or ray_bounds.end.x > right:
		return _ordered_rows
	if _bands.has(cell):
		return _bands[cell]
	if _bands.size() >= MAX_VIEW_BANDS:
		return _ordered_rows
	var local := PackedInt32Array()
	for row in _ordered_rows:
		var bounds := _box_bounds[row]
		if bounds.end.x >= left and bounds.position.x <= right:
			local.append(row)
	_bands[cell] = local
	return local


func _pixel(local_camera: Vector3, k: Dictionary) -> Vector2:
	return _review_pixel(local_camera, k, _pinhole_coefficients(k))


func _pinhole_coefficients(k: Dictionary) -> PackedFloat64Array:
	# Hoist only the exact fields used by the current undistorted path.
	# For a calibrated distorted lens, keep the original shared kernel.
	if k.get("k1", 0.0) != 0.0 or k.get("k2", 0.0) != 0.0:
		return PackedFloat64Array()
	return PackedFloat64Array([k.cx, k.cy, k.fx, k.fy, k.width, k.height])


func _review_pixel(at: Vector3, k: Dictionary, pinhole: PackedFloat64Array) -> Vector2:
	var z: float = -at.z
	if z > MAX_FORWARD_M:
		return Vector2(-1, -1)
	if not pinhole.is_empty():
		# Match the original scalar binary64 calculation and the exact
		# strict image bounds, before constructing a packed Vector2.
		if z <= 0.0 or not at.is_finite():
			return Vector2(-1, -1)
		var x: float = at.x / z
		var y: float = -at.y / z
		if absf(x) < 1.0e100 and absf(y) < 1.0e100:
			var u: float = pinhole[0] + pinhole[2] * x
			var v: float = pinhole[1] + pinhole[3] * y
			return Vector2(u, v) if u >= 0 and v >= 0 and u < pinhole[4] and v < pinhole[5] else Vector2(-1, -1)
	var projected := Optics._project_known_intrinsics(k, at.x, -at.y, z)
	return Vector2(projected.pixel[0], projected.pixel[1]) if projected.has("pixel") else Vector2(-1, -1)
