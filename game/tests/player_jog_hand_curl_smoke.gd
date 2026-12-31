extends SceneTree
## Exercise ordinary Street jogging and relaxed walking through keyboard input.
const VIEW := Vector2i(960, 540)
var _census := "--census-only" in OS.get_cmdline_user_args()
var _raster_diagnostics: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("Native hand comparison requires a renderer")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Street was not focused in the original Title")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var actor := current_scene.get_node("Walker") as CharacterBody3D
	var avatar: Node = actor.get("_avatar")
	var camera := root.get_camera_3d()
	for i in 12:
		await physics_frame
	var start := actor.position
	if camera == null or avatar.get("_jog_finger_weight") != 0.0:
		return _fail("Opening idle pose was not neutral")
	for hand_side in 2:
		var hand: MeshInstance3D = avatar.get("_shoulders")[hand_side].get_node("ForearmAndHand")
		var rig: Skeleton3D = avatar.get("_arm_rigs")[hand_side]
		rig.force_update_all_bone_transforms()
		var forearm_skin := rig.get_bone_global_pose(1) * rig.get_bone_global_rest(1).affine_inverse()
		var finger_skin := rig.get_bone_global_pose(3) * rig.get_bone_global_rest(3).affine_inverse()
		if rig.get_bone_parent(3) != 1 or not rig.get_bone_pose(3).is_equal_approx(rig.get_bone_rest(3)) \
				or not forearm_skin.is_equal_approx(finger_skin):
			return _fail("Neutral fingers did not inherit exactly the forearm skin transform")
		var arrays := hand.mesh.surface_get_arrays(0)
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		for i in range(0, bones.size(), 4):
			if bones[i+2] == 3 and absf(weights[i+1] + weights[i+2] - 1.0) > 0.000001:
				return _fail("Neutral finger skin has non-unit total weight")

	var light := Vector3.ZERO
	for node in current_scene.get_children():
		if node is DirectionalLight3D and node.shadow_enabled:
			light = node.global_basis.z
	_key(KEY_W, true)
	var peak := 0.0
	var samples := 0
	var filmed := false
	for i in 87:
		await physics_frame
		if i % 3 or avatar.get("_jog_finger_weight") < 0.92:
			continue
		var projection := _projected_motion(avatar, camera, light, actor.global_position.y - 0.90)
		peak = maxf(peak, projection[0])
		samples += 1
		if not _census and not filmed and projection[0] >= 1.6:
			filmed = await _compare(actor, avatar, camera, projection[1], projection[2], i)
	if peak < 1.6 or samples < 12 or actor.position.distance_to(start) < 3.0:
		return _fail("Not enough visible fingertip travel in the live jog: %s" % peak)
	if not _census and not filmed:
		print("GSA_OTA_PLAYER_JOG_HAND_DIAGNOSTICS ", JSON.stringify(_raster_diagnostics))
		return _fail("No stable normal-camera image shows the fingertips relaxing")
	_key(KEY_SHIFT, true)
	for i in 54:
		await physics_frame
	if not is_zero_approx(avatar.get("_jog_finger_weight")):
		return _fail("Fingers did not relax into the ordinary slower walk")
	_key(KEY_SHIFT, false)
	for i in 45:
		await physics_frame
	if avatar.get("_jog_finger_weight") < 0.8:
		return _fail("Jog curl did not resume after releasing Shift")
	_key(KEY_W, false)
	actor.start_door_approach()
	if avatar.get("_jog_finger_weight") != 0.0:
		return _fail("Door approach did not restore the stock hand")
	var shape := actor.get("_capsule") as CapsuleShape3D
	if not is_equal_approx(shape.height, 1.8) or not is_equal_approx(shape.radius, 0.27):
		return _fail("Visible grip altered the collision capsule")
	if not _census:
		var steps: AudioStreamPlayer3D = actor.get("_footsteps")
		var until := Time.get_ticks_msec() + 700
		while steps.playing and Time.get_ticks_msec() < until:
			OS.delay_msec(4)
			await process_frame
		if steps.playing:
			return _fail("Footstep stream did not retire")
		# A stopped stream can still have references in the mix queue.
		# Fixed-FPS simulation frames do not guarantee real mixer time.
		var grace := clampi(ceili(AudioServer.get_output_latency() * 3000.0), 80, 750)
		var retired := Time.get_ticks_msec() + grace
		while Time.get_ticks_msec() < retired:
			OS.delay_msec(4)
			await process_frame
	var scene_id := current_scene.get_instance_id()
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	if is_instance_id_valid(scene_id):
		return _fail("Street did not retire")
	print("GSA_OTA_PLAYER_JOG_HAND_SCENE_RETIRED_PASS")
	print("GSA_OTA_PLAYER_JOG_HAND_CENSUS_PASS" if _census else "GSA_OTA_PLAYER_JOG_HAND_NATIVE_PASS")
	print("GSA_OTA_PLAYER_JOG_HAND_PROJECTED ", JSON.stringify([samples, peak]))
	quit()


func _projected_motion(avatar: Node, camera: Camera3D, light: Vector3, floor_y: float) -> Array:
	var peak := 0.0
	var hands: Array[Rect2i] = []
	var cast_shadows: Array[Rect2i] = []
	for side in 2:
		var near := Rect2()
		var shadows := Rect2()
		var rig: Skeleton3D = avatar.get("_arm_rigs")[side]
		rig.force_update_all_bone_transforms()
		var hand: MeshInstance3D = avatar.get("_shoulders")[side].get_node("ForearmAndHand")
		var arrays := hand.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var fore := rig.get_bone_global_pose(1) * rig.get_bone_global_rest(1).affine_inverse()
		var finger := rig.get_bone_global_pose(3) * rig.get_bone_global_rest(3).affine_inverse()
		for i in vertices.size():
			if bones[4*i+2] != 3:
				continue
			var p := vertices[i]
			var a := hand.to_global(fore * p)
			var b := hand.to_global((fore * p).lerp(finger * p, weights[4*i+2]))
			if camera.is_position_behind(a) or camera.is_position_behind(b):
				continue
			var pa := camera.unproject_position(a)
			var pb := camera.unproject_position(b)
			if not root.get_visible_rect().has_point(pa) or not root.get_visible_rect().has_point(pb):
				continue
			peak = maxf(peak, pa.distance_to(pb))
			for value: Vector2 in [pa, pb]:
				near = Rect2(value, Vector2.ONE) if near == Rect2() else near.expand(value)
			if light.y > 0.2:
				for point: Vector3 in [a, b]:
					var projected := point - light * ((point.y - floor_y) / light.y)
					if camera.is_position_behind(projected):
						continue
					var e := camera.unproject_position(projected)
					shadows = Rect2(e, Vector2.ONE) if shadows == Rect2() else shadows.expand(e)
		if near.has_area():
			hands.append(Rect2i(near.grow(4.0)))
		if shadows.has_area():
			cast_shadows.append(Rect2i(shadows.grow(10.0)))
	return [peak, hands, cast_shadows]


func _inside(mask: Array[Rect2i], point: Vector2i) -> bool:
	for rect in mask:
		if rect.has_point(point):
			return true
	return false


func _compare(actor: CharacterBody3D, avatar: Node, camera: Camera3D,
		hands: Array[Rect2i], cast_shadows: Array[Rect2i], tick: int) -> bool:
	var amount: float = avatar.get("_jog_finger_weight")
	var actor_pose := actor.global_transform
	var viewpoint := camera.global_transform
	# The keyboard route selects the real pose/camera before pausing.
	# Let the renderer upload each deferred skin update before reading RGB.
	paused = true
	var a := await _rendered_pose(avatar, 0.0)
	var b := await _rendered_pose(avatar, amount)
	var aa := await _rendered_pose(avatar, 0.0)
	await _rendered_pose(avatar, amount)
	var fixed := actor.global_transform.is_equal_approx(actor_pose) \
		and camera.global_transform.is_equal_approx(viewpoint)
	paused = false
	var out := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if a.is_empty() or a.size() != b.size() or a.size() != aa.size():
		_raster_diagnostics.append([tick, "readback", a.size(), b.size(), aa.size()])
		return false
	var stride := a.size() / (VIEW.x * VIEW.y)
	if stride != 3 and stride != 4:
		_raster_diagnostics.append([tick, "format", stride])
		return false
	var inside := 0
	var outside := 0
	var shadow := 0
	var energy := 0
	var repeat_changes := 0
	for i in VIEW.x * VIEW.y:
		var at := i * stride
		if a[at] != aa[at] or a[at+1] != aa[at+1] or a[at+2] != aa[at+2]:
			repeat_changes += 1
		var delta := maxi(absi(a[at]-b[at]),maxi(absi(a[at+1]-b[at+1]),absi(a[at+2]-b[at+2])))
		if delta <= 2:
			continue
		var point := Vector2i(i % VIEW.x, i / VIEW.x)
		if _inside(hands, point):
			inside += 1
			energy = maxi(energy, delta)
		elif _inside(cast_shadows, point):
			shadow += 1
		else:
			outside += 1
	_raster_diagnostics.append([tick, fixed, repeat_changes, inside, energy, shadow, outside,
		str(hands), str(cast_shadows)])
	if not fixed or a != aa or outside != 0 or inside < 6 or energy < 8:
		if not out.is_empty():
			_save_raster(a, stride, out.path_join("jog-hand-debug-%d-neutral.png" % tick))
			_save_raster(b, stride, out.path_join("jog-hand-debug-%d-relaxed.png" % tick))
		return false
	if not out.is_empty() and (not _save_raster(a, stride, out.path_join("jog-hands-neutral.png")) \
			or not _save_raster(b, stride, out.path_join("jog-hands-relaxed.png"))):
		return false
	print("GSA_OTA_PLAYER_JOG_HAND_RASTER ", JSON.stringify([inside, energy, shadow, outside, tick]))
	return true


func _rendered_pose(avatar: Node, amount: float) -> PackedByteArray:
	avatar.set_jog_fingers(amount)
	_force_pose(avatar)
	await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	return im.get_data() if im != null and im.get_size() == VIEW else PackedByteArray()


func _save_raster(bytes: PackedByteArray, stride: int, path: String) -> bool:
	var format := Image.FORMAT_RGB8 if stride == 3 else Image.FORMAT_RGBA8
	return Image.create_from_data(VIEW.x, VIEW.y, false, format, bytes).save_png(path) == OK


func _force_pose(avatar: Node) -> void:
	for rig: Skeleton3D in avatar.get("_arm_rigs"):
		rig.force_update_all_bone_transforms()


func _key(code: Key, down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = down
	key.shift_pressed = code == KEY_SHIFT and down
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
