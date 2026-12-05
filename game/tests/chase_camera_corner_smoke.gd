extends SceneTree

const SurveyCar = preload("res://street/survey_car.gd")
const STEP := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var set := Node3D.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	set.add_child(camera)
	var car := SurveyCar.new()
	car.position = Vector3(0, 0.62, 0)
	set.add_child(car)
	var wall := StaticBody3D.new()
	wall.position = Vector3(1.65, 2.4, 2.8)
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.85, 3, 1.60)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	wall.add_child(collider)
	set.add_child(wall)
	root.add_child(set)
	car.set_physics_process(false)
	await physics_frame
	await physics_frame

	var focus := car.global_position + Vector3.UP * 0.68
	var ideal := focus + Vector3(0, 1.95, 5.8)
	var old := ideal + Vector3.RIGHT * 3.8
	var old_focus := focus + Vector3.RIGHT * 4.0
	var eased := old.lerp(ideal, STEP * 6.0)
	if not _ray(car, old_focus, old).is_empty() or not _ray(car, focus, ideal).is_empty():
		_fail("Fixture must start visible and have an unblocked ideal view")
		return
	var hit := _ray(car, focus, eased)
	if hit.is_empty():
		_fail("Fixture did not put the eased view behind the wall")
		return

	camera.global_position = old
	car._update_camera(STEP)
	if not _ray(car, focus, camera.global_position).is_empty():
		_fail("Eased view still crosses the corner wall")
		return
	var clearance := focus.distance_to(hit.position) - camera.global_position.distance_to(focus)
	if clearance < 0.20:
		_fail("Camera did not leave clearance before the corner wall")
		return
	print("GSA_OTA_CHASE_CORNER_CLEAR %.3f m" % clearance)

	# With the corner behind us, return to the normal chase offset gradually.
	wall.queue_free()
	await process_frame
	await physics_frame
	await physics_frame
	var previous := camera.global_position
	car._update_camera(STEP)
	var expected := previous.lerp(ideal, STEP * 6.0)
	if not camera.global_position.is_equal_approx(expected):
		_fail("Camera did not smoothly release after the corner cleared")
		return
	print("GSA_OTA_CHASE_CORNER_PASS")
	quit()


func _ray(car: SurveyCar, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [car.get_rid()])
	return car.get_world_3d().direct_space_state.intersect_ray(query)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
