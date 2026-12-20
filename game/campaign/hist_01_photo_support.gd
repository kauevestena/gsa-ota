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


func add_rendered_wall(frontage: String, wall: AABB, sidewalk_top_y: float) -> void:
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
	_faces.append({
		"id": frontage, "west": west, "base_y": base_y, "south_z": south, "wall": wall,
		"support_cells": support_cells,
	})


func add_rendered_box(bounds: AABB, owner: String, name: String, semantic_owner: String = "") -> void:
	_ordered_rows.append(_box_bounds.size())
	_box_bounds.append(bounds)
	_boxes.append({"bounds": bounds, "owner": owner, "name": name,
		"semantic_owner": owner if semantic_owner.is_empty() else semantic_owner})
	_bands.clear()


func surface_count() -> int:
	return _faces.size()


func receipt(capture_id: String, optic_pose: Transform3D, k: Dictionary) -> Dictionary:
	var from := optic_pose.origin
	var inverse := optic_pose.affine_inverse()
	var candidates: Array[String] = []
	var pixel_size: Dictionary = {}
	if Optics._valid_intrinsics(k):
		for face: Dictionary in _faces:
			var south: float = face.south_z
			if from.z <= south:
				continue
			for cell: Dictionary in face.support_cells:
				var center: Vector3 = cell.center
				if not _inside(inverse * center, k):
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
					var pixel := _pixel(inverse * corners[corner], k)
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
	return possible


func _cell_blocked(from: Vector3, to: Vector3, possible: PackedInt32Array) -> bool:
	var individual := AABB(from, Vector3.ZERO).expand(to).grow(0.001)
	for index in possible:
		var box := _box_bounds[index]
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
	var from := optic_pose.origin
	var inverse := optic_pose.affine_inverse()
	var visible: Array[Dictionary] = []
	for face: Dictionary in _faces:
		var wall: AABB = face.wall
		var mid := wall.get_center()
		mid.z = wall.end.z
		if from.z <= mid.z:
			continue
		var center_px := _pixel(inverse * mid, k)
		if center_px.x < 0.0:
			continue
		var delta := wall.size * 0.325  # 65% of each half dimension, like the original evaluator.
		var offsets: Array[Vector3] = [Vector3.ZERO, Vector3(-delta.x, -delta.y, 0),
			Vector3(-delta.x, delta.y, 0), Vector3(delta.x, -delta.y, 0), Vector3(delta.x, delta.y, 0)]
		var clear := 0
		for offset: Vector3 in offsets:
			var target := mid + offset
			if _inside(inverse * target, k) and first_blocker(from, target, face.id, true).is_empty():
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


func _inside(local_camera: Vector3, k: Dictionary) -> bool:
	return _pixel(local_camera, k).x >= 0.0


func _pixel(local_camera: Vector3, k: Dictionary) -> Vector2:
	if -local_camera.z > MAX_FORWARD_M:
		return Vector2(-1, -1)
	# The current Scout lens is undistorted. Stay in scalar binary64 until
	# the original image-bound check, then return the same Vector2.
	if k.get("k1", 0.0) == 0.0 and k.get("k2", 0.0) == 0.0:
		var z: float = -local_camera.z
		if z <= 0.0 or not local_camera.is_finite():
			return Vector2(-1, -1)
		var x: float = local_camera.x / z
		var y: float = -local_camera.y / z
		# Extreme values use the kernel's full nonfinite/radial handling.
		if absf(x) < 1.0e100 and absf(y) < 1.0e100:
			var u: float = k.cx + k.fx * x
			var v: float = k.cy + k.fy * y
			return Vector2(u, v) if Optics._inside(k, u, v) else Vector2(-1, -1)
	var projected := Optics._project_known_intrinsics(k, local_camera.x, -local_camera.y, -local_camera.z)
	if not projected.has("pixel"):
		return Vector2(-1, -1)
	return Vector2(projected.pixel[0], projected.pixel[1])
