extends SceneTree
## From the title, leave the player, convoy and survey car at their authored
## starts. The three ambient vehicles must pass the stationary survey car and
## circulate, not simply look mobile for the first few seconds near spawn.

const AmbientCar = preload("res://street/ambient_car.gd")
const SIMULATION_TICKS := 5400
const WEST_CURB_X := -27.35

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var cargo := current_scene.get_node_or_null("TrafficDockVan") as AmbientCar
	if cargo == null:
		_fail("Default traffic is missing the moving depot delivery van")
		return
	var cars: Array[AmbientCar] = [current_scene.get_node("TrafficWest"),
		current_scene.get_node("TrafficEast"), cargo]
	var shell := cargo.get_node("TrafficDelivery") as MeshInstance3D
	var colliders := cargo.find_children("*", "CollisionShape3D", false, false)
	if colliders.size() != 1:
		_fail("The moving depot van must keep one traffic collider")
		return
	var collider := colliders[0] as CollisionShape3D
	var collider_box := collider.shape as BoxShape3D
	if collider_box == null or not collider_box.size.is_equal_approx(Vector3(1.73, 1.24, 3.82)) \
			or not collider.transform.is_equal_approx(Transform3D.IDENTITY):
		_fail("The moving depot van moved or resized the shared traffic collider")
		return
	var outline := shell.mesh.get_aabb()
	var triangles := int(shell.mesh.get_faces().size() / 3.0)
	const REAR_GUARD_TRIANGLES := 16
	const REAR_HINGE_TRIANGLES := 16
	const SLIDE_GUIDE_TRIANGLES := 8
	const PLATE_RECESS_TRIANGLES := 10
	const FRONT_PLATE_TRIANGLES := 4 # Exact opaque bumper plate, verified separately.
	const WHEEL_SECTOR_TRIANGLES := 64 # Four authored wheels, two extra sectors each.
	const GRILLE_SLAT_TRIANGLES := 6 # Three exact grille faces, verified separately.
	const LENS_OPTICS_TRIANGLES := 8 # Four neutral optical strips, verified separately.
	const UTILITY_MIRROR_TRIANGLES := 16 # 20 stock replaced by 36 scoped faces.
	var untrimmed := triangles - REAR_GUARD_TRIANGLES - REAR_HINGE_TRIANGLES - SLIDE_GUIDE_TRIANGLES - PLATE_RECESS_TRIANGLES - FRONT_PLATE_TRIANGLES - WHEEL_SECTOR_TRIANGLES - GRILLE_SLAT_TRIANGLES - LENS_OPTICS_TRIANGLES - UTILITY_MIRROR_TRIANGLES
	if shell.mesh.get_surface_count() != 1 or untrimmed > 800 or \
			outline.end.y < 0.900 or outline.end.y > 0.950 or \
			absf(outline.position.x) > 0.96 or outline.end.x > 0.96 or \
			absf(outline.position.z) > 1.985 or outline.end.z > 1.985:
		_fail("Depot van escaped the original horizontal traffic envelope or single-shell budget")
		return
	if untrimmed != 782 + 4 + 8 + 6:
		_fail("The delivery fascia must keep its original shell, rear latch and paired wipers in addition to the verified trim")
		return
	if not _verify_delivery_fascia(shell):
		_fail("The delivery van needs upright lamps, stacked indicators and a wide front grille")
		return
	var survey: Node3D = current_scene.get_node("SurveyCar")
	var walker: Node3D = current_scene.get_node("Walker")
	for frame in 15:
		await physics_frame
	var parked := survey.global_transform
	var standing := walker.global_position
	var travelled := [0.0, 0.0, 0.0]
	var previous := [cars[0]._distance, cars[1]._distance, cargo._distance]
	var idle := [0, 0, 0]
	var longest_idle := 0
	var min_outline_gap := INF
	var min_survey_centers := INF
	var min_traffic_centers := INF
	for frame in SIMULATION_TICKS:
		await physics_frame
		for index in cars.size():
			var car := cars[index]
			for neighbor in range(index + 1, cars.size()):
				min_traffic_centers = minf(min_traffic_centers, car.global_position.distance_to(cars[neighbor].global_position))
			var distance := fposmod(car._distance - previous[index], car._route_length)
			travelled[index] += distance
			previous[index] = car._distance
			idle[index] = idle[index] + 1 if is_zero_approx(distance) else 0
			longest_idle = maxi(longest_idle, idle[index])
			min_survey_centers = minf(min_survey_centers, car.global_position.distance_to(parked.origin))
			# Conservative rectangle enclosing both traffic silhouettes,
			# including mirrors and bumpers, evaluated in world coordinates.
			for x in [-0.96, 0.96]:
				for z in [-1.985, 1.985]:
					var corner := car.to_global(Vector3(x, 0.0, z))
					min_outline_gap = minf(min_outline_gap, corner.x - WEST_CURB_X)
	var laps := [travelled[0] / cars[0]._route_length,
		travelled[1] / cars[1]._route_length, travelled[2] / cargo._route_length]
	print("Moving depot van: %d triangles, %.3f m roof, %.3f laps, closest traffic centres %.3f m."
		% [triangles, cargo.global_position.y + outline.end.y, laps[2], min_traffic_centers])
	if min_traffic_centers < 5.0:
		_fail("The moving depot van does not preserve spacing in ordinary traffic")
		return
	print("Default traffic: %.3f / %.3f laps; longest wait %d ticks; survey-car centre gap %.3f m; west curb outline gap %.3f m."
		% [laps[0], laps[1], longest_idle, min_survey_centers, min_outline_gap])
	if not survey.global_transform.is_equal_approx(parked) or not walker.global_position.is_equal_approx(standing):
		_fail("The default-route check moved the player or parked survey car")
	elif laps.min() < 2.0 or longest_idle > 4:
		_fail("The stationary survey car stops default ambient traffic from circulating")
	elif min_survey_centers < 3.0 or min_outline_gap < 0.50:
		_fail("The west traffic lane passes too close to the car or sidewalk")
	else:
		print("GSA_OTA_MOVING_DEPOT_VAN_PASS")
		print("GSA_OTA_DEFAULT_TRAFFIC_TWO_LOOPS_PASS")
		quit()

func _verify_delivery_fascia(shell: MeshInstance3D) -> bool:
	# Inspect the built mesh rather than the source drawing parameters.
	var arrays := shell.mesh.surface_get_arrays(0)
	var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var grille := AABB()
	var lamp := [AABB(), AABB()]
	var amber := [AABB(), AABB()]
	var counts := [0, 0, 0, 0, 0]
	for i in verts.size():
		var p := verts[i]
		if p.z < -1.878 or p.z > -1.864:
			continue
		var side := int(p.x > 0)
		if colors[i].to_html(false) in ["29312d", "535b53"]:
			grille = AABB(p, Vector3.ZERO) if counts[0] == 0 else grille.expand(p)
			counts[0] += 1
		elif colors[i].to_html(false) in ["a8aea0", "e4e2d1"]:
			lamp[side] = AABB(p, Vector3.ZERO) if counts[side + 1] == 0 else lamp[side].expand(p)
			counts[side + 1] += 1
		elif colors[i].is_equal_approx(Color("#be8145")):
			amber[side] = AABB(p, Vector3.ZERO) if counts[side + 3] == 0 else amber[side].expand(p)
			counts[side + 3] += 1
	if counts.min() < 4 or grille.size.x < 1.28:
		return false
	for side in 2:
		var lens: AABB = lamp[side]
		var turn: AABB = amber[side]
		if lens.size.y < 0.106 or lens.size.x > 0.166 or turn.end.y >= lens.position.y or \
				not is_equal_approx(turn.position.x, lens.position.x) or not is_equal_approx(turn.size.x, lens.size.x):
			return false
	print("GSA_OTA_DELIVERY_VAN_FASCIA_PASS")
	return true


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
