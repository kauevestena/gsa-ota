extends SceneTree
## Check fitted outer door art during ordinary boarding on either side.

const Car = preload("res://street/survey_car.gd")
const OUTER := "DoorPanel"
const COLLIDER := Vector3(1.73, 1.24, 3.82)
const BOTTOM := Vector2(-0.2008, 0.8098)
const BELT := Vector2(0.08, 0.88)
const TOP := Vector2(0.28, 0.81)
const NOSE := -0.774
const TAIL := 0.214

var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _baseline := "--baseline" in OS.get_cmdline_user_args()
var _car: Car


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _output.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Door screenshots require a renderer")
		return
	for index in [1, 0]:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		current_scene.get_node("Center/Content/Street").pressed.emit()
		await scene_changed
		_car = current_scene.get_node("SurveyCar") as Car
		for tick in 5:
			await physics_frame
		if not _baseline and not _verify_skin(index):
			return
		if not await _board(index):
			return
		var street_id := current_scene.get_instance_id()
		var playbacks: Array[WeakRef] = []
		if DisplayServer.get_name() != "headless":
			# Occupation is first observed on a physics tick. Let the
			# engine, tires and scrub nodes start in the normal process
			# callback before the test witnesses their retirement.
			for attempt in 12:
				await process_frame
				playbacks = _active_playbacks(current_scene)
				if playbacks.size() >= 3:
					break
			if playbacks.size() < 3:
				_fail("Expected all three occupied vehicle audio playbacks")
				return
		_key(KEY_ESCAPE, true)
		var returned := false
		for tick in 30:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == "res://Title.tscn":
				returned = true
				break
		_key(KEY_ESCAPE, false)
		if not returned:
			_fail("Esc did not return from the occupied survey car to the title")
			return
		_car = null
		if not await _retire_street(street_id, playbacks):
			return
	print("GSA_OTA_SURVEY_DOOR_AUDIO_DRAIN_PASS 2")
	print("GSA_OTA_SURVEY_DOOR_OUTER_SKIN_BASELINE_CAPTURED" if _baseline else "GSA_OTA_SURVEY_DOOR_OUTER_SKIN_PASS")
	quit.call_deferred()


func _active_playbacks(street: Node) -> Array[WeakRef]:
	var result: Array[WeakRef] = []
	var players := street.find_children("*", "AudioStreamPlayer", true, false)
	players.append_array(street.find_children("*", "AudioStreamPlayer3D", true, false))
	for player in players:
		if player.playing:
			var playback: AudioStreamPlayback = player.get_stream_playback()
			if playback != null:
				result.append(weakref(playback))
	return result


func _remaining_playbacks(playbacks: Array[WeakRef]) -> int:
	var count := 0
	for playback in playbacks:
		if playback.get_ref() != null:
			count += 1
	return count


func _retire_street(street_id: int, playbacks: Array[WeakRef]) -> bool:
	# The normal title transition must free the scene before the next
	# route. Let the actual mixer release playback refs; never bypass its
	# teardown or weaken the workflow's leak/error guard.
	for i in 4:
		await process_frame
	if is_instance_id_valid(street_id):
		return _fail("The boarded Street did not retire")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var quiet_until := Time.get_ticks_msec() + 300
		while Time.get_ticks_msec() < quiet_until:
			await process_frame
	var deadline := Time.get_ticks_msec() + 2000
	while _remaining_playbacks(playbacks) > 0 and Time.get_ticks_msec() < deadline:
		OS.delay_msec(10)
		await process_frame
	if _remaining_playbacks(playbacks) != 0:
		return _fail("Street audio playback survived title transition")
	print("Door route retired %d audio playbacks" % playbacks.size())
	return true


func _verify_skin(index: int) -> bool:
	var side := -1.0 if index == 0 else 1.0
	var door: Node3D = _car._front_doors[index]
	var skin := door.get_node_or_null(OUTER) as MeshInstance3D
	if skin == null or skin.mesh.get_surface_count() != 1 or skin.mesh.get_faces().size() / 3 > 160:
		return _fail("The outer door and rub strip need one bounded mesh surface")
	var finish := skin.material_override as StandardMaterial3D
	if finish == null or not finish.vertex_color_use_as_albedo or finish.next_pass != null or \
			finish.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return _fail("The outer door must use a single opaque material")
	var points: PackedVector3Array = skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var buffers := skin.mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = buffers[Mesh.ARRAY_INDEX]
	var colors: PackedColorArray = buffers[Mesh.ARRAY_COLOR]
	var inner_low := 0
	var inner_high := 0
	for at in indices:
		var point := _car.to_local(skin.to_global(points[at]))
		var shade := colors[at].to_html(false)
		if shade not in ["3c4039", "716b59"]:
			continue
		var width := lerpf(BELT.y, TOP.y, inverse_lerp(BELT.x, TOP.x, point.y)) if point.y > BELT.x else \
			lerpf(0.808, BELT.y, inverse_lerp(-0.2008, BELT.x, point.y))
		if side * point.x > width - 0.025:
			return _fail("Color from the inside door card reached the exterior skin")
		inner_low += int(shade == "3c4039")
		inner_high += int(shade == "716b59")
	if inner_low != 6 or inner_high != 6:
		return _fail("Both two-triangle interior card panels must retain their dedicated colors")
	var deepest := 0.0
	var relief := 0.0
	var edge_hits := 0
	for local_point in points:
		var p := _car.to_local(skin.to_global(local_point))
		# The same surface also contains the inner card and window frame.
		if p.y < BOTTOM.x - 0.0001 or p.y > TOP.x + 0.0001 or p.z < NOSE - 0.0001 or p.z > TAIL + 0.0001:
			continue
		var lower := BOTTOM if p.y < BELT.x else BELT
		var upper := BELT if p.y < BELT.x else TOP
		var old_x := lerpf(lower.y, upper.y, inverse_lerp(lower.x, upper.x, p.y))
		var x := p.x * side
		if x < old_x - 0.025:
			continue
		if x > 0.8851:
			return _fail("The stamped skin crossed the original door envelope")
		if absf(p.z - NOSE) < 0.0001 or absf(p.z - TAIL) < 0.0001 or \
				absf(p.y - BOTTOM.x) < 0.0001 or absf(p.y - TOP.x) < 0.0001:
			edge_hits += 1
			if absf(x - old_x) > 0.0001:
				return _fail("A fixed sill, glass edge or shut line was moved")
		deepest = maxf(deepest, old_x - x)
		relief = maxf(relief, x - old_x)
	var old_handle := Vector3(side * 0.843, 0.226, 0.103)
	if not _car.to_local(_car.front_door_handle(index)).is_equal_approx(old_handle):
		return _fail("Door art moved the boarding handle")
	var colliders := _car.find_children("*", "CollisionShape3D", false, false)
	if colliders.size() != 1 or not (colliders[0].shape as BoxShape3D).size.is_equal_approx(COLLIDER):
		return _fail("Door art changed the vehicle collider")
	if deepest < 0.016 or relief < 0.008 or edge_hits < 20:
		return _fail("Door skin lacks stamped relief or continuous original edges")
	print("GSA_OTA_SURVEY_DOOR_INTERIOR_PASS %d" % index)
	print("Front door %d: %.0f/160 batched triangles, %.1f mm inset, %.1f mm molding, %d fixed edge samples." %
		[index, skin.mesh.get_faces().size() / 3, deepest * 1000.0, relief * 1000.0, edge_hits])
	return true


func _board(index: int) -> bool:
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var door: Node3D = _car._front_doors[index]
	if index == 1:
		_key(KEY_A, true)
		_key(KEY_W, true)
		for tick in 18:
			await physics_frame
		_key(KEY_A, false)
		_key(KEY_W, false)
		for tick in 28:
			await physics_frame
	else:
		# Same controlled opposite-door starting mark as the entry suite.
		walker.global_position = _car.to_global(Vector3(-1.50, 0.28, 0.55))
		for tick in 15:
			await physics_frame
	if not await _capture(index, "closed"):
		return false
	_key(KEY_E, true)
	for tick in 2:
		await physics_frame
	_key(KEY_E, false)
	var captured := false
	var anchor := door.to_global(Vector3(0.0, 0.115, 0.90))
	for tick in 240:
		await physics_frame
		if not captured and absf(door.rotation.y) >= deg_to_rad(47.0):
			if door.to_global(Vector3(0.0, 0.115, 0.90)).distance_to(anchor) < 0.65:
				return _fail("The painted door did not travel with its normal hinge")
			if absf(_car._front_doors[1 - index].rotation.y) > 0.00001:
				return _fail("The opposite door moved")
			if not await _capture(index, "opening"):
				return false
			captured = true
		if _car.occupied:
			break
	if not captured or not _car.occupied or absf(door.rotation.y) > 0.00001:
		return _fail("Normal E boarding did not open and close that door")
	return true


func _capture(index: int, label: String) -> bool:
	if _output.is_empty():
		return true
	await RenderingServer.frame_post_draw
	var camera := root.get_camera_3d()
	if camera != current_scene.get_node("Camera"):
		return _fail("Door view requires the active street camera")
	print("DOOR_VIEW %d %s: car %s door %s camera %s" %
		[index, label, _car.global_transform, _car._front_doors[index].global_transform, camera.global_transform])
	var image := root.get_texture().get_image()
	if image == null or image.save_png(_output.path_join("door-%d-%s.png" % [index, label])) != OK:
		return _fail("Could not save the normal door view")
	return true


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	if code == KEY_ESCAPE:
		Input.flush_buffered_events()


func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false
