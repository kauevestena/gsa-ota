extends "res://tests/drive_loop_smoke.gd"
## Ordinary movement from the title; the proposed parked car never changes
## the existing sidewalk, route, camera, or mount selection.

const PARK_MARK := Vector3(24.28, 0.0, 6.0)
const PARCEL_SIZE := Vector3(1.452, 1.334, 2.89)
const ORIGINAL_MARKS := {
	"DepotParkedWagon": Vector3(16.62, 0.67, -7.2),
	"DepotServicePickup": Vector3(16.56, 0.67, 10.8),
	"DepotPanelVan": Vector3(16.54, 0.67, -11.62),
}
const AMBIENT_NAMES := ["TrafficWest", "TrafficEast", "TrafficDockVan"]

var _walker: CharacterBody3D
var _lowest_loop_gap := INF


func _run() -> void:
	await _enter_street()
	if not _verify_parcel():
		return
	_walker = current_scene.get_node("Walker")
	# Reach the public eastern sidewalk entirely through actual inputs.
	if not await _walk_to(KEY_S, 2, 24.7, 1.0) or not await _walk_to(KEY_D, 0, 26.16, 1.0) \
			or not await _walk_to(KEY_W, 2, 16.5, -1.0):
		return
	var start := _walker.position
	_key(KEY_SHIFT, true)
	_key(KEY_W, true)
	await _hold(462)
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	var walked := start.z - _walker.position.z
	if walked < 11.8 or absf(_walker.position.x - start.x) > 0.013:
		_fail("The ordinary eastern sidewalk must remain walkable past the runabout.")
		return
	if not await _walk_to(KEY_S, 2, PARK_MARK.z + 0.20, 1.0):
		return
	# An intentional walk into the side panel really needs the added collider.
	_key(KEY_SHIFT, true)
	_key(KEY_A, true)
	await _hold(118)
	_key(KEY_A, false)
	_key(KEY_SHIFT, false)
	var stop_gap := _walker.position.x - (PARK_MARK.x + PARCEL_SIZE.x * 0.5)
	if stop_gap < 0.26 or stop_gap > 0.30:
		_fail("The runabout did not physically stop the walker at its parcel edge: %s" % stop_gap)
		return
	_key(KEY_E, true)
	await _hold(12)
	_key(KEY_E, false)
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	var parked: StaticBody3D = current_scene.get_node("EastOuterRunabout")
	if car.occupied or parked.global_position != PARK_MARK:
		_fail("The parked runabout must never become a vehicle/mount.")
		return
	await _enter_street()
	car = current_scene.get_node("SurveyCar")
	_key(KEY_E, true)
	await _hold(4)
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car):
		_fail("The original survey car failed to board from Title.")
		return
	var trace_gap := INF
	for target: Vector2 in ROUTE:
		if not await _drive_toward(car, target):
			_fail("Could not follow the unchanged road loop at %s" % target)
			return
		var hull := car.global_transform * AABB(Vector3(-0.95, -0.676, -2.0), Vector3(1.90, 1.54, 4.0))
		trace_gap = minf(trace_gap, _parcel_gap(hull))
	for key: Key in [KEY_W, KEY_A, KEY_D, KEY_SPACE]:
		_key(key, false)
	if trace_gap < 2.0 or _distance_m < 150:
		_fail("The original keyboard loop lacks clear separation from the parked parcel.")
		return
	print("Runabout: walked %.3f m, physical stop %.3f m, driven %.3f m, ambient separation %.3f m."
			% [walked, stop_gap, _distance_m, _lowest_loop_gap])
	print("GSA_OTA_DEPOT_RUNABOUT_PASS")
	quit()


func _verify_parcel() -> bool:
	var parked := current_scene.get_node_or_null("EastOuterRunabout") as StaticBody3D
	if parked == null or parked.global_position != PARK_MARK or not is_equal_approx(parked.rotation.y, PI):
		_fail("Keep the original runabout on the exact outer-road parcel.")
		return false
	var model := parked.get_node_or_null("RunaboutBody") as MeshInstance3D
	var shape := parked.get_node_or_null("ParkedParcel") as CollisionShape3D
	var mat := model.material_override as StandardMaterial3D if model != null else null
	if shape == null or not shape.shape is BoxShape3D or (shape.shape as BoxShape3D).size != PARCEL_SIZE \
			or shape.disabled or parked.get_child_count() != 2 or parked.collision_layer != 1 \
			or not shape.position.is_equal_approx(Vector3.UP * PARCEL_SIZE.y * 0.5) \
			or model == null or model.mesh == null or model.mesh.get_surface_count() != 1 \
			or model.mesh.get_faces().size() != 730 * 3 or mat == null or mat.next_pass != null \
			or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or not mat.vertex_color_use_as_albedo:
		_fail("The runabout needs one opaque surface and only its static box collider.")
		return false
	var art := model.get_aabb()
	var parcel := AABB(Vector3(-PARCEL_SIZE.x * 0.5, 0.0, -PARCEL_SIZE.z * 0.5), PARCEL_SIZE)
	if not parcel.encloses(art) or not art.size.is_equal_approx(Vector3(1.4502, 1.325, 2.874)) \
			or not is_zero_approx(art.position.y):
		_fail("Keep the tiny runabout on the road and within the same parcel.")
		return false
	for incumbent: String in ORIGINAL_MARKS:
		if current_scene.get_node(incumbent).global_position != ORIGINAL_MARKS[incumbent]:
			_fail("Existing parked vehicle moved: " + incumbent)
			return false
	var pavement := current_scene.get_node_or_null("OuterSidewalks") as MultiMeshInstance3D
	# The dummy renderer doesn't read back MultiMesh transforms. Verify
	# known frontage/road bounds in headless, and the real instance when drawn.
	var outer_edge := 25.5
	var frontage := 29.5
	if pavement == null or pavement.multimesh == null or pavement.multimesh.instance_count != 3:
		_fail("The original outer pedestrian pavement is missing.")
		return false
	if DisplayServer.get_name() != "headless":
		var eastern := pavement.multimesh.get_instance_transform(0)
		if not is_equal_approx(eastern.origin.x - eastern.basis.x.length() * 0.5, outer_edge) \
				or not is_equal_approx(eastern.origin.x + eastern.basis.x.length() * 0.5, frontage):
			_fail("The existing rendered east sidewalk changed.")
			return false
	if frontage - outer_edge < 4.0 or outer_edge - (PARK_MARK.x + PARCEL_SIZE.x * 0.5) < 0.48:
		_fail("The parked parcel must stay off the original four-metre paved pedestrian frontage.")
		return false
	return _verify_ambient_loop()


func _verify_ambient_loop() -> bool:
	# Sweep the unmodified baked route ahead of physics, including the
	# existing larger render cull box and one-metre test_move lookahead.
	for name: String in AMBIENT_NAMES:
		var actor := current_scene.get_node(name)
		var route: Curve3D = actor.get("route")
		var mesh: MeshInstance3D = actor.get("_shell")
		var route_length := route.get_baked_length()
		var steps := int(ceil(route_length / 0.05))
		for i in steps:
			var s := route_length * i / steps
			var center := _lane(route, s, route_length)
			var dir := _lane(route, s + 0.5, route_length) - _lane(route, s - 0.5, route_length)
			var yaw := atan2(-dir.x, -dir.z)
			var pose := Transform3D(Basis(Vector3.UP, yaw), center)
			var hull := pose * mesh.custom_aabb
			var tangent := center.direction_to(_lane(route, s + 1.5, route_length))
			var test_motion := _lane(route, s + 5.0 / 60.0, route_length) - center + tangent
			var ahead := hull
			ahead.position += test_motion
			var gap := _parcel_gap(hull.merge(ahead))
			_lowest_loop_gap = minf(_lowest_loop_gap, gap)
			if gap < 0.42:
				_fail("The new parcel blocks the original ambient route or its stop probe: %s" % gap)
				return false
	return true


func _lane(route: Curve3D, s: float, length: float) -> Vector3:
	var p := route.sample_baked(fposmod(s, length), true)
	p.y = 0.67
	return p


func _parcel_gap(probe: AABB) -> float:
	var lo := PARK_MARK - PARCEL_SIZE * 0.5
	var hi := PARK_MARK + PARCEL_SIZE * 0.5
	var dx := maxf(maxf(lo.x - probe.end.x, probe.position.x - hi.x), 0.0)
	var dz := maxf(maxf(lo.z - probe.end.z, probe.position.z - hi.z), 0.0)
	return Vector2(dx, dz).length()


func _enter_street() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed


func _walk_to(key: Key, axis: int, target: float, sign_dir: float) -> bool:
	_key(KEY_SHIFT, true)
	_key(key, true)
	for _tick in 2000:
		await physics_frame
		if (target - _walker.position[axis]) * sign_dir <= 0.0:
			_key(key, false)
			_key(KEY_SHIFT, false)
			return true
	_key(key, false)
	_key(KEY_SHIFT, false)
	_fail("Player could not reach the existing outer sidewalk from the title.")
	return false


func _hold(frames: int) -> void:
	for _tick in frames:
		await physics_frame
