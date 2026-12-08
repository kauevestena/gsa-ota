extends SceneTree
## From the title, leave the player, convoy and survey car at their authored
## starts. The two ambient cars must pass the stationary survey car and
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
	var cars: Array[AmbientCar] = [current_scene.get_node("TrafficWest"), current_scene.get_node("TrafficEast")]
	var survey: Node3D = current_scene.get_node("SurveyCar")
	var walker: Node3D = current_scene.get_node("Walker")
	for frame in 15:
		await physics_frame
	var parked := survey.global_transform
	var standing := walker.global_position
	var travelled := [0.0, 0.0]
	var previous := [cars[0]._distance, cars[1]._distance]
	var idle := [0, 0]
	var longest_idle := 0
	var min_outline_gap := INF
	var min_survey_centers := INF
	for frame in SIMULATION_TICKS:
		await physics_frame
		for index in cars.size():
			var car := cars[index]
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
	var laps := [travelled[0] / cars[0]._route_length, travelled[1] / cars[1]._route_length]
	print("Default traffic: %.3f / %.3f laps; longest wait %d ticks; survey-car centre gap %.3f m; west curb outline gap %.3f m."
		% [laps[0], laps[1], longest_idle, min_survey_centers, min_outline_gap])
	if not survey.global_transform.is_equal_approx(parked) or not walker.global_position.is_equal_approx(standing):
		_fail("The default-route check moved the player or parked survey car")
	elif laps.min() < 2.0 or longest_idle > 4:
		_fail("The stationary survey car stops default ambient traffic from circulating")
	elif min_survey_centers < 3.0 or min_outline_gap < 0.50:
		_fail("The west traffic lane passes too close to the car or sidewalk")
	else:
		print("GSA_OTA_DEFAULT_TRAFFIC_TWO_LOOPS_PASS")
		quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
