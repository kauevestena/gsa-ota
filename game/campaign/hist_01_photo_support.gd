extends RefCounted
## Provisional acquisition geometry only. This code knows the authored
## scene, not image validity, exposure, privacy, or an estimator's inputs.

const Optics := preload("res://science/camera_kernel.gd")
const PROFILE := "ota-commerce-south-strip-v1"
const CELL_M := 2.0
const COLS := 4
const MAX_FORWARD_M := 100.0

var _faces: Array[Dictionary] = []
var _boxes: Array[Dictionary] = []


func add_rendered_wall(frontage: String, wall: AABB, sidewalk_top_y: float) -> void:
	var base_y := maxf(wall.position.y, sidewalk_top_y)
	if wall.size.x < CELL_M * COLS or wall.end.y - base_y < CELL_M or wall.size.z <= 0.0:
		return
	_faces.append({
		"id": frontage, "west": wall.get_center().x - CELL_M * COLS * 0.5,
		"base_y": base_y, "south_z": wall.end.z,
	})


func add_rendered_box(bounds: AABB, owner: String, name: String) -> void:
	_boxes.append({"bounds": bounds, "owner": owner, "name": name})


func surface_count() -> int:
	return _faces.size()


func receipt(capture_id: String, optic_pose: Transform3D, k: Dictionary) -> Dictionary:
	var from := optic_pose.origin
	var inverse := optic_pose.affine_inverse()
	var candidates: Array[String] = []
	var pixel_size: Dictionary = {}
	for face: Dictionary in _faces:
		var south: float = face.south_z
		if from.z <= south:
			continue
		for column in range(COLS):
			var west: float = face.west + column * CELL_M
			var bottom: float = face.base_y
			var center := Vector3(west + CELL_M * 0.5, bottom + CELL_M * 0.5, south)
			if not _inside(inverse * center, k):
				continue
			var corners: Array[Vector3] = [
				Vector3(west, bottom, south), Vector3(west + CELL_M, bottom, south),
				Vector3(west, bottom + CELL_M, south), Vector3(west + CELL_M, bottom + CELL_M, south)]
			var clear := first_blocker(from, center, face.id).is_empty()
			var min_pixel := Vector2(INF, INF)
			var max_pixel := Vector2(-INF, -INF)
			for point: Vector3 in corners:
				# Full corners must project into the frame. An inset ray tests
				# opaque scene occlusion without sampling a shared cell edge.
				var pixel := _pixel(inverse * point, k)
				if not clear or pixel.x < 0.0 \
						or not first_blocker(from, center.lerp(point, 0.9), face.id).is_empty():
					clear = false
					break
				min_pixel = min_pixel.min(pixel)
				max_pixel = max_pixel.max(pixel)
			if clear:
				var id := "%s/%s/%d" % [PROFILE, face.id, column]
				candidates.append(id)
				var span := max_pixel - min_pixel
				pixel_size[id] = minf(span.x, span.y)
	return {
		"capture_id": capture_id, "support_profile": PROFILE, "cell_size_m": CELL_M,
		"candidate_cell_ids": candidates, "projected_min_side_px": pixel_size,
		"photo_validity": "not_evaluated",
		"quality_eligible_cell_ids": [],
	}


## Only already-captured, current-profile receipts are supplied by the live roll.
## Derive frontage groups from known cell IDs, not from intended target metadata.
func summarize_receipts(receipts: Array[Dictionary]) -> Dictionary:
	var authored: Dictionary = {}
	for face: Dictionary in _faces:
		for column in range(COLS):
			authored["%s/%s/%d" % [PROFILE, face.id, column]] = face.id
	var cells: Dictionary = {}
	var frontages: Dictionary = {}
	for receipt: Dictionary in receipts:
		if receipt.get("support_profile") != PROFILE:
			continue
		for id: String in receipt.candidate_cell_ids:
			if authored.has(id):
				cells[id] = true
				frontages[authored[id]] = true
	var cell_ids := cells.keys()
	var frontage_ids := frontages.keys()
	cell_ids.sort()
	frontage_ids.sort()
	return {"candidate_cell_ids": cell_ids, "frontages_with_candidates": frontage_ids}


func first_blocker(from: Vector3, to: Vector3, target: String) -> String:
	var ray_bounds := AABB(from, Vector3.ZERO).expand(to).grow(0.001)
	for box: Dictionary in _boxes:
		if box.owner == target or not box.bounds.intersects(ray_bounds):
			continue
		if box.bounds.intersects_segment(from, to) != null:
			return box.name
	return ""


func _inside(local_camera: Vector3, k: Dictionary) -> bool:
	return _pixel(local_camera, k).x >= 0.0


func _pixel(local_camera: Vector3, k: Dictionary) -> Vector2:
	if -local_camera.z > MAX_FORWARD_M:
		return Vector2(-1, -1)
	var projected := Optics.project(k, [local_camera.x, -local_camera.y, -local_camera.z])
	if not projected.has("pixel"):
		return Vector2(-1, -1)
	return Vector2(projected.pixel[0], projected.pixel[1])
