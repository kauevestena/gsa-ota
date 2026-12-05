extends SceneTree

const Walker = preload("res://street/walker.gd")
const STEP := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := Node3D.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	scene.add_child(camera)
	var walker := Walker.new()
	walker.position = Vector3(0, 0.9, 0)
	scene.add_child(walker)
	var wall := StaticBody3D.new()
	wall.position = Vector3(1.85, 2.2, 2.4)
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 3.0, 1.4)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	wall.add_child(collider)
	scene.add_child(wall)
	root.add_child(scene)
	walker.set_physics_process(false)
	await physics_frame
	await physics_frame

	var focus := walker.global_position + Vector3.UP * 0.50
	var ideal := walker.global_position + Walker.CAMERA_OFFSET
	var old := ideal + Vector3.RIGHT * 3.8
	var old_focus := focus + Vector3.RIGHT * 4.0
	var eased := old.lerp(ideal, STEP * 8.0)
	if not _ray(walker, old_focus, old).is_empty() or not _ray(walker, focus, ideal).is_empty():
		_fail("Fixture must have an open start and ideal camera position")
		return
	if _ray(walker, focus, eased).is_empty():
		_fail("Unconstrained eased camera did not cross the fixture wall")
		return

	camera.global_position = old
	walker._update_camera(STEP)
	if not _ray(walker, focus, camera.global_position).is_empty():
		_fail("Walking camera still crosses the corner wall")
		return

	wall.queue_free()
	await process_frame
	await physics_frame
	await physics_frame
	var previous := camera.global_position
	walker._update_camera(STEP)
	if not camera.global_position.is_equal_approx(previous.lerp(ideal, STEP * 8.0)):
		_fail("Walking camera did not ease back after the corner")
		return
	print("GSA_OTA_WALK_CORNER_PASS")
	quit()


func _ray(walker: Walker, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [walker.get_rid()])
	return walker.get_world_3d().direct_space_state.intersect_ray(query)


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
