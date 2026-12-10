extends SceneTree
## Check the skinned surveyor against the solid frontage during real controls.
## Window trim is not a collider and may still occlude the sleeve from view.
const TEST_FRONTAGE := [
	AABB(Vector3(-13.7, 0.0, -5.5), Vector3(13.0, 11.0, 13.0)),
	AABB(Vector3(-13.7, 0.0, -19.6), Vector3(13.0, 13.0, 12.0)),
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	_key(KEY_ENTER, true)
	await physics_frame
	await physics_frame
	_key(KEY_ENTER, false)
	for i in 90:
		if current_scene != null and current_scene.name == "SaoDatum":
			break
		await physics_frame
	if current_scene == null or current_scene.name != "SaoDatum":
		quit(1)
		return
	var w: CharacterBody3D = current_scene.get_node("Walker")
	var person: Node3D = w._avatar
	var authored_scale: Vector3 = person._body.scale
	var camera := root.get_camera_3d()
	for i in 26:
		await physics_frame
	_key(KEY_W, true)
	for i in 365:
		await physics_frame
	_key(KEY_W, false)
	_key(KEY_D, true)
	for i in 96:
		await physics_frame
		if w.is_on_wall():
			break
	if not w.is_on_wall() or w.global_position.x > -13.8 or w.global_position.x < -14.10 or w.global_position.z < -7.0 or w.global_position.z > -3.0:
		push_error("Public approach did not settle by the intended frontage")
		quit(1)
		return
	var checks := 0
	for key: Key in [KEY_S, KEY_W]:
		_key(key, true)
		var dir := 0
		for tick in 122:
			await physics_frame
			if tick < 15 or tick % 3 != 0:
				continue
			if not w.is_on_wall() or not w.is_on_floor() or root.get_camera_3d() != camera:
				continue
			var travel := w.get_real_velocity()
			if absf(absf(travel.z) - 4.5 / sqrt(2.0)) > 0.050 or absf(travel.x) > 0.015 or _sleeve_inside_wall(person):
				push_error("Wall-side jogging changed movement or put an arm into the frontage")
				quit(1)
				return
			dir += 1
		_key(key, false)
		if dir < 34:
			push_error("Not enough genuine wall contact samples")
			quit(1)
			return
		checks += dir
	_key(KEY_D, false)
	_key(KEY_A, true)
	for tick in 28:
		await physics_frame
	_key(KEY_A, false)
	if (w.is_on_wall() or w._wall_arm != Vector2.ZERO or person._wall_body_active
			or person._body.scale != authored_scale):
		push_error("Wall-side pose did not release in the open street")
		quit(1)
		return
	print("GSA_OTA_WALL_SLEEVE_CLEAR_PASS ", checks)
	quit()


func _sleeve_inside_wall(person: Node3D) -> bool:
	for rig: Skeleton3D in person._arm_rigs:
		for child in rig.get_parent().get_children():
			if not child is MeshInstance3D or (child.name not in ["Sleeve","ForearmAndHand"]):
				continue
			var part := child as MeshInstance3D
			var arrays := part.mesh.surface_get_arrays(0)
			var world_pose: Array[Transform3D] = []
			for i in rig.get_bone_count():
				world_pose.append(rig.global_transform * rig.get_bone_global_pose(i) * part.skin.get_bind_pose(i))
			for i in arrays[Mesh.ARRAY_VERTEX].size():
				var v: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
				var point := Vector3.ZERO
				for slot in 4:
					var idx: int = int(i) * 4 + slot
					var weight: float = arrays[Mesh.ARRAY_WEIGHTS][idx]
					if weight > 0.0:
						point += (world_pose[arrays[Mesh.ARRAY_BONES][idx]] * v) * weight
				for slab: AABB in TEST_FRONTAGE:
					# Ignore approximate boundary points, not interior vertices.
					if slab.grow(-0.004).has_point(point):
						return true
	return false


func _key(k: Key, held: bool) -> void:
	var event := InputEventKey.new()
	event.keycode=k
	event.physical_keycode=k
	event.pressed=held
	Input.parse_input_event(event)
	Input.flush_buffered_events()
