extends SceneTree
const RouteMap = preload("res://street/survey_route_map.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var map := RouteMap.new()
	root.add_child(map)
	map.set_process(false)
	var car := Node3D.new()
	root.add_child(car)
	for angle in [0.0, PI / 5.0, -PI / 4.0, PI]:
		for point: Vector3 in [Vector3(3, 0, -4), Vector3(-100, 0, 70)]:
			car.transform = Transform3D(Basis(Vector3.UP, angle), point)
			map.car = car
			map._process(0.0)
			# The old drawing used these exact vertices in map coordinates.
			var center := (RouteMap.MAP_SIZE * 0.5 + Vector2(point.z, -point.x) * 1.82).clamp(
				Vector2(7, 7), RouteMap.MAP_SIZE - Vector2(7, 7))
			var fwd := -car.global_transform.basis.z
			var heading := Vector2(fwd.z, -fwd.x).normalized()
			var normal := heading.orthogonal()
			var expected := [center + heading * 6.5, center - heading * 4.5 + normal * 4.0,
				center - heading * 2.0, center - heading * 4.5 - normal * 4.0]
			var local := [Vector2(6.5, 0), Vector2(-4.5, 4), Vector2(-2, 0), Vector2(-4.5, -4)]
			for i in 4:
				if not map._arrow.visible or (map._arrow.transform * local[i]).distance_to(expected[i]) > 0.00002:
					return _fail("Map arrow direction or clamped center changed")
	map.hide()
	car.position = Vector3.ZERO
	map._process(0.0)
	map.show()
	map._process(0.0)
	if map._arrow.position != RouteMap.MAP_SIZE * .5:
		return _fail("Open map must use the current vehicle pose")
	# A perfectly vertical vehicle has no arrow direction in the ENU plane.
	car.basis = Basis(Vector3.RIGHT, -Vector3.BACK, Vector3.UP)
	map._process(0.0)
	if map._arrow.visible:
		return _fail("A vertical heading has no map arrow")
	car.basis = Basis.IDENTITY
	map._process(0.0)
	if not map._arrow.visible:
		return _fail("Horizontal heading must restore the arrow")
	car.free()
	map._process(0.0)
	if map._arrow.visible:
		return _fail("The map retained a vehicle that no longer exists")
	map.car = Node3D.new()
	root.add_child(map.car)
	map._process(0.0)
	if not map._arrow.visible:
		return _fail("A new vehicle at the same pose must show its arrow")
	print("GSA_OTA_DEPOT_ROUTE_ARROW_PASS 8")
	quit(0)


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
