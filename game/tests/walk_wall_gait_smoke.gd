extends SceneTree
## Probe the live collision shell from the ordinary third-person camera.
## Aligning the rendered surveyor must not change any movement speed.

const Walker = preload("res://street/walker.gd")
const TICKS := 120
const SETTLE := 36


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	var camera := root.get_camera_3d()
	if not await _probe(walker, camera, "open diagonal", Vector3(-24.0, 0.9, 5.0), KEY_W, 4.5, false) or \
		not await _probe(walker, camera, "north along facade", Vector3(-14.35, 0.9, 5.0), KEY_W, 4.5 / sqrt(2.0), true) or \
		not await _probe(walker, camera, "south along facade", Vector3(-14.35, 0.9, -4.0), KEY_S, 4.5 / sqrt(2.0), true) or \
		not await _probe(walker, camera, "blocked head-on", Vector3(-14.35, 0.9, 4.0), 0, 0.0, true) or \
		not await _probe_blocked_corner(walker, camera):
		quit(1)
		return
	print("GSA_OTA_WALL_JOG_PASS")
	quit()


func _probe(walker: Walker, camera: Camera3D, label: String, spawn: Vector3,
		tangent_key: Key, expected_speed: float, along_wall: bool) -> bool:
	walker.global_position = spawn
	walker.velocity = Vector3.ZERO
	for tick in 12:
		await physics_frame
	var previous := walker.global_position
	var prior_contact := walker._contact_index(walker._stride)
	var wall_ticks := 0
	var held_ticks := 0
	var contacts := 0
	var maximum_error := 0.0
	var distance := 0.0
	var lift := 0.0
	_key(KEY_D, true)
	if tangent_key != 0:
		_key(tangent_key, true)
	for tick in TICKS:
		await physics_frame
		var displacement := walker.global_position - previous
		previous = walker.global_position
		var contact := walker._contact_index(walker._stride)
		if tick >= SETTLE:
			wall_ticks += int(walker.is_on_wall())
			held_ticks += int(walker._shoe_held[0] or walker._shoe_held[1])
			distance += Vector2(displacement.x, displacement.z).length()
			if not walker.is_on_floor() or camera != root.get_camera_3d():
				_release(tangent_key)
				push_error("%s: left the production camera or lost the floor" % label)
				return false
			if displacement.length_squared() > 0.000009:
				var yaw := atan2(-displacement.x, -displacement.z)
				var error := absf(angle_difference(walker._avatar.rotation.y, yaw))
				maximum_error = maxf(maximum_error, error)
				contacts += int(contact > prior_contact and 1.0 - smoothstep(0.12, 0.85, error) > 0.55)
			var ground := walker.global_position.y + walker._avatar.position.y
			for ankle: Node3D in walker._avatar._ankles:
				var sole := ankle.to_global(Vector3.DOWN * walker._avatar.SOLE_HEIGHT)
				lift = maxf(lift, sole.y - ground)
		prior_contact = contact
	_release(tangent_key)
	var speed := distance * 60.0 / float(TICKS - SETTLE)
	var summary := "%s: %.3f m/s, %.3f degrees, %.3f m lift, %d hold ticks, %d eligible contacts" % \
		[label, speed, rad_to_deg(maximum_error), lift, held_ticks, contacts]
	print(summary)
	var moving := expected_speed > 0.0
	if absf(speed - expected_speed) > 0.04 or wall_ticks != (TICKS - SETTLE if along_wall else 0) or \
		(moving and (maximum_error > 0.06 or lift < 0.18 or held_ticks < 35 or contacts < 3)) or \
		(not moving and (lift > 0.01 or held_ticks != 0 or contacts != 0)):
		push_error("Wall-jog pose or movement regression: " + summary)
		return false
	return true


func _probe_blocked_corner(walker: Walker, camera: Camera3D) -> bool:
	# Two neutral test-only walls on the street slab keep the physics, rig,
	# keyboard and ordinary camera live without changing any city collider.
	_wall(Vector3(5.60, 1.0, 52.4), Vector3(0.20, 2.0, 3.0))
	_wall(Vector3(4.50, 1.0, 51.40), Vector3(3.0, 2.0, 0.20))
	walker.global_position = Vector3(4.68, 0.902, 51.773)
	walker.velocity = Vector3.ZERO
	_key(KEY_D, true)
	for tick in 65:
		await physics_frame
	var start := walker.global_position
	var facing := walker._avatar.rotation.y
	var feet: Array[Vector3] = [walker._avatar._ankles[0].global_position, walker._avatar._ankles[1].global_position]
	var shoe_travel := 0.0
	var capsule_travel := 0.0
	var head_turn := 0.0
	var grounded := true
	_key(KEY_W, true)
	for tick in 27:
		await physics_frame
		grounded = grounded and walker.is_on_floor() and walker.is_on_wall()
		capsule_travel = maxf(capsule_travel, start.distance_to(walker.global_position))
		head_turn = maxf(head_turn, absf(walker._avatar._head_pivot.rotation.y))
		for side in 2:
			shoe_travel = maxf(shoe_travel, walker._avatar._ankles[side].global_position.distance_to(feet[side]))
	_key(KEY_W, false)
	_key(KEY_D, false)
	var turn := absf(angle_difference(facing, walker._avatar.rotation.y))
	print("Blocked corner: root %.3f mm, shoes %.3f mm, body %.2f degrees, glance %.2f degrees" % [
		capsule_travel * 1000.0, shoe_travel * 1000.0, rad_to_deg(turn), rad_to_deg(head_turn)])
	if not grounded or capsule_travel > 0.003 or shoe_travel > 0.003 or turn > 0.0001 or head_turn < 0.29:
		push_error("A blocked turn must keep both feet planted while the head follows the input")
		return false
	for tick in 16:
		await physics_frame
	if not is_zero_approx(walker._avatar._head_pivot.rotation.y):
		push_error("Blocked look did not return to neutral")
		return false
	start = walker.global_position
	_key(KEY_A, true)
	for tick in 18:
		await physics_frame
	_key(KEY_A, false)
	if start.x - walker.global_position.x < 1.20 or camera != root.get_camera_3d():
		push_error("The planted corner pose affected movement or the camera on exit")
		return false
	print("GSA_OTA_BLOCKED_CORNER_PLANTED_PASS")
	return true


func _wall(at: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	wall.add_child(collision)
	var surface := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	surface.mesh = mesh
	wall.add_child(surface)
	current_scene.add_child(wall)


func _release(tangent_key: Key) -> void:
	_key(KEY_D, false)
	if tangent_key != 0:
		_key(tangent_key, false)


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
