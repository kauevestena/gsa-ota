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
		not await _probe(walker, camera, "blocked head-on", Vector3(-14.35, 0.9, 4.0), 0, 0.0, true):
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


func _release(tangent_key: Key) -> void:
	_key(KEY_D, false)
	if tangent_key != 0:
		_key(tangent_key, false)


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
