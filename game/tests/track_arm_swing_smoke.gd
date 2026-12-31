extends "res://tests/street_cast_review.gd"
## Observe both arms from the normal keyboard route; no staged pose or camera.

const VIEW := Vector2i(960, 540)
var _framing := "--framing-only" in OS.get_cmdline_user_args()


func _run() -> void:
	if DisplayServer.get_name() == "headless" and not _framing:
		return _fail("The arm-swing comparison requires a renderer")
	var accepted := await _observe_arms()
	# The observation coroutine has returned, dropping its scene and render
	# references. Leave the render callback before asking Godot to exit.
	RenderingServer.render_loop_enabled = true
	if accepted and not _framing:
		accepted = await _finish_footstep_mix()
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _framing:
		await RenderingServer.frame_post_draw
		await process_frame
	if not accepted:
		return _fail("Both sleeves must read during the ordinary walking pass")
	print("GSA_OTA_TRACK_ARM_FRAMING_PASS 2" if _framing else "GSA_OTA_TRACK_ARM_NATIVE_PASS 2")
	quit.call_deferred(0)


func _finish_footstep_mix() -> bool:
	var walker = current_scene.get_node("Walker")
	var footsteps = walker._footsteps
	if footsteps == null:
		printerr("The native walk did not initialize footsteps")
		return false
	# Fixed simulation frames can run faster than the Dummy audio clock.
	# Let the last one-shot finish before destroying its owning player.
	var until := Time.get_ticks_msec() + 800
	while footsteps.playing and Time.get_ticks_msec() < until:
		OS.delay_msec(4)
		await process_frame
	if footsteps.playing:
		printerr("The final walk step did not finish mixing")
		return false
	# Give the mixer a full real-time buffer to retire the completed playback.
	var grace_ms := maxi(40, ceili(AudioServer.get_output_latency() * 2000.0))
	var idle_until := Time.get_ticks_msec() + grace_ms
	while Time.get_ticks_msec() < idle_until:
		OS.delay_msec(4)
		await process_frame
	print("GSA_OTA_TRACK_ARM_MIX_RETIRED_PASS")
	return true


func _observe_arms() -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var resident = current_scene.get_node("Pedestrians").get_child(3)
	var model = resident.get_node("StreetHuman")
	var camera := root.get_camera_3d()
	if model.outfit_id != "track jacket":
		printerr("The live resident is not the track jacket")
		return false
	RenderingServer.render_loop_enabled = false
	var tick := 0
	var hits := {}
	for leg: Array in [[KEY_D, 445], [KEY_W, 520], [0, 540]]:
		if leg[0] != 0:
			_key(leg[0], true)
		for i in leg[1]:
			await physics_frame
			tick += 1
			if tick < 905 or tick % 2 != 1 or not walker.is_on_floor() or root.get_camera_3d() != camera:
				continue
			var depth: float = -(camera.global_transform.affine_inverse() * model.global_position).z
			if depth < 3.0 or depth > 6.4 or resident._wait_shift > 0.0001 or resident._yield_rate < 0.95:
				continue
			var active = resident._legs[resident._active_leg(resident._elapsed)]
			var age: float = resident._elapsed - active.starts_at
			if age < 0.35 or active.travel_time - age < 0.35:
				continue
			if not _readable(walker, camera, model.to_global(Vector3.UP * 0.045),
					model.to_global(Vector3.UP * 1.72), depth):
				continue
			for side in 2:
				if hits.has(side):
					continue
				var shoulder: Node3D = model._shoulders[side]
				var candidate := shoulder.rotation.z
				var stock: float = model._shoulder_rest[side].basis.orthonormalized().get_euler().z
				var outward := (candidate - stock) * (-1.0 if side == 0 else 1.0)
				if outward < 0.040 or outward > 0.058:
					continue
				var b := _limb_bounds(shoulder, camera)
				shoulder.rotation.z = stock
				model._fit_shoulder(side)
				var a := _limb_bounds(shoulder, camera)
				shoulder.rotation.z = candidate
				model._fit_shoulder(side)
				var comparison := a.merge(b).grow(7)
				if a == Rect2() or b == Rect2() or not root.get_visible_rect().grow(-12.0).encloses(comparison):
					continue
				if _framing:
					print("GSA_OTA_TRACK_ARM_FRAMING ", JSON.stringify([tick, side, depth, outward]))
					hits[side] = true
					continue
				var actor_pose := walker.global_transform
				var camera_pose := camera.global_transform
				paused = true
				RenderingServer.render_loop_enabled = true
				shoulder.rotation.z = stock
				model._fit_shoulder(side)
				var raw_a := await _frame()
				shoulder.rotation.z = candidate
				model._fit_shoulder(side)
				var raw_b := await _frame()
				shoulder.rotation.z = stock
				model._fit_shoulder(side)
				var raw_aa := await _frame()
				shoulder.rotation.z = candidate
				model._fit_shoulder(side)
				RenderingServer.render_loop_enabled = false
				paused = false
				if raw_a.is_empty() or raw_a != raw_aa or raw_a.size() != raw_b.size() \
						or walker.global_transform != actor_pose or camera.global_transform != camera_pose:
					RenderingServer.render_loop_enabled = true
					printerr("The stock arm image or camera did not repeat exactly")
					return false
				var changed := _local_pixels(raw_a, raw_b, Rect2i(comparison))
				if changed < 0:
					RenderingServer.render_loop_enabled = true
					printerr("The hand motion changed pixels outside the arm")
					return false
				if changed >= 12:
					hits[side] = true
					print("GSA_OTA_TRACK_ARM_RGB ", JSON.stringify([tick, side, depth, changed]))
			if hits.size() == 2:
				break
		if leg[0] != 0:
			_key(leg[0], false)
		if hits.size() == 2:
			break
	return hits.size() == 2


func _limb_bounds(shoulder: Node3D, camera: Camera3D) -> Rect2:
	var total := Rect2()
	for mesh_name: String in ["Sleeve", "ForearmAndHand"]:
		var mesh := shoulder.get_node(mesh_name) as MeshInstance3D
		var rig := mesh.get_node(mesh.skeleton) as Skeleton3D
		var surface := mesh.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
		var binds: PackedInt32Array = surface[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = surface[Mesh.ARRAY_WEIGHTS]
		for i in vertices.size():
			var local := Vector3.ZERO
			for j in 4:
				var index := i * 4 + j
				if weights[index] <= 0.0001:
					continue
				var bind := binds[index]
				local += rig.get_bone_global_pose(mesh.skin.get_bind_bone(bind)) * mesh.skin.get_bind_pose(bind) * vertices[i] * weights[index]
			var world := mesh.to_global(local)
			if camera.is_position_behind(world):
				return Rect2()
			var at := camera.unproject_position(world)
			total = Rect2(at, Vector2.ONE) if total == Rect2() else total.expand(at)
	return total


func _frame() -> PackedByteArray:
	# Let Skeleton3D publish the changed skin before the frozen frame.
	await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	return shot.get_data() if shot != null and shot.get_size() == VIEW else PackedByteArray()


func _local_pixels(a: PackedByteArray, b: PackedByteArray, area: Rect2i) -> int:
	var hits := 0
	var stride := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var j := i * stride
		var d := maxi(absi(a[j]-b[j]), maxi(absi(a[j+1]-b[j+1]), absi(a[j+2]-b[j+2])))
		if d > 0 and not area.has_point(Vector2i(i % VIEW.x, i / VIEW.x)):
			return -1
		hits += int(d >= 12)
	return hits
