extends "res://tests/drive_loop_smoke.gd"
const Art := preload("res://street/street_vehicle_art.gd")
const MOVE_MARKS := [Vector3(-17.8, 0.90, -1.0), Vector3(-15.8, 0.90, 29.8)]
const VIEW := Vector2i(960, 540)
const RECESS_CORNERS := [Vector3(0.236, -0.024, 1.834), Vector3(0.213, 0.116, 1.834),
	Vector3(0.179, -0.011, 1.828), Vector3(0.173, 0.085, 1.828)]
var _witness := {"shade": false, "sun": false}
var _geometry_only := "--geometry-only" in OS.get_cmdline_user_args()


func _run() -> void:
	# Compare the live baked van against the same mesh without its molded
	# surround. The test never adds a production skin or debug toggle.
	var van := Art.make_fleet_car(Art.Style.DELIVERY, Color("#8a9986"))
	var trial: ArrayMesh = van.mesh
	var arrays := trial.surface_get_arrays(0)
	var old_indices := PackedInt32Array()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0, indices.size(), 3):
		var recess := true
		for n in range(i, i + 3):
			var p := verts[indices[n]]
			p.x = absf(p.x)
			var authored := false
			for corner: Vector3 in RECESS_CORNERS:
				authored = authored or p.is_equal_approx(corner)
			recess = recess and authored
		if not recess:
			old_indices.append_array(indices.slice(i, i + 3))
	van.free()
	# The independent four-triangle front plate stays in both rear-surround meshes.
	if indices.size() - old_indices.size() != 30 or old_indices.size() != (840 + 64 + 6 + 8 + 16 + 4) * 3:
		return _fail("Unexpected opaque delivery surround or stock shell triangle count: "+str(indices.size()/3)+" "+str(old_indices.size()/3))
	arrays[Mesh.ARRAY_INDEX] = old_indices
	var old_node := Art._make_mesh_instance(arrays)
	var stock: ArrayMesh = old_node.mesh
	old_node.free()
	if stock.get_aabb() != trial.get_aabb():
		return _fail("The delivery surround changed the shell bounds")
	if _geometry_only:
		print("GSA_OTA_DELIVERY_PLATE_SCOPE_PASS 938 10")
		quit()
		return
	if DisplayServer.get_name() == "headless":
		return _fail("The moving plate comparison needs a renderer")
	for mark: Vector3 in MOVE_MARKS:
		await _capture(mark, stock, trial)
		if _witness.sun and _witness.shade:
			break
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not (_witness.sun and _witness.shade):
		return _fail("No accepted sun/shade pair from ordinary walking camera")
	print("GSA_OTA_DELIVERY_PLATE_NATIVE_PASS 2")
	quit()


func _capture(mark: Vector3, stock: ArrayMesh, trial: ArrayMesh) -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Title lost keyboard focus")
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var actor: CharacterBody3D = current_scene.get_node("Walker")
	var van: CharacterBody3D = current_scene.get_node("TrafficDockVan")
	var shell: MeshInstance3D = van.get_node("TrafficDelivery")
	if shell.mesh.get_aabb() != trial.get_aabb() or shell.mesh.get_faces() != trial.get_faces():
		_fail("Candidate differs from the live delivery van silhouette bounds")
		return
	var ball := root.get_camera_3d()
	var sunlight := Vector3.ZERO
	for child in current_scene.get_children():
		if child is DirectionalLight3D and child.shadow_enabled:
			sunlight = child.global_basis.z
			break
	if sunlight == Vector3.ZERO:
		_fail("No main street sun")
		return
	actor.global_position = mark
	RenderingServer.render_loop_enabled = false
	_key(KEY_W, true)
	for tick in 12:
		await physics_frame
	_key(KEY_W, false)
	for tick in range(2700):
		await physics_frame
		var center := van.to_global(_posed_body(Vector3(0.0, 0.048, 1.834), shell))
		var distance := center.distance_to(ball.global_position)
		var outward := van.global_basis.z
		if distance < 6.0 or distance > 14.5 or outward.dot(center.direction_to(ball.global_position)) < 0.32:
			continue
		var crop := Rect2()
		var first := true
		var fully_in_front := true
		for x: float in [-0.237, 0.237]:
			for h: float in [-0.025, 0.117]:
				var world := van.to_global(_posed_body(Vector3(x, h, 1.834), shell))
				if ball.is_position_behind(world):
					fully_in_front = false
					continue
				var px := ball.unproject_position(world)
				crop = Rect2(px, Vector2.ONE) if first else crop.expand(px)
				first = false
		if first or not fully_in_front or crop.size.x < 10 or crop.size.y < 2 or not Rect2(Vector2.ZERO, VIEW).grow(-25).encloses(crop):
			continue
		if not _visible(center + outward * 0.005, ball.global_position, van, actor):
			continue
		var lit := outward.dot(sunlight) > 0.16 and _visible(center + outward * 0.012, center + sunlight * 50.0, van, actor)
		var group := "sun" if lit else "shade"
		if _witness[group]:
			continue
		var local := Rect2i(crop.grow(6))
		# All three draws observe one fixed frame of the real moving route,
		# with the active lamps, shader, wheels and camera state preserved.
		shell.mesh = stock
		var a := _pixels()
		shell.mesh = trial
		var b := _pixels()
		shell.mesh = stock
		var aa := _pixels()
		if a.is_empty() or b.size() != a.size() or a != aa:
			_fail("Stock A/A in the live route was not exact")
			return
		var evidence := _scan(a, b, local)
		# The inset registration panel must show up at gameplay scale.
		if evidence.x >= 8 and evidence.y == 0 and evidence.z >= 14:
			_witness[group] = true
		if _witness.sun and _witness.shade:
			break


func _posed_body(point: Vector3, shell: MeshInstance3D) -> Vector3:
	# Match sprung-shell roll then pitch before projecting its proposed crop.
	# The collision transform by itself does not contain those visual tilts.
	var roll: Variant = shell.get_instance_shader_parameter(&"chassis_lean_basis")
	var pitch: Variant = shell.get_instance_shader_parameter(&"chassis_pitch_basis")
	if roll is Vector2:
		var from_roll := Vector2(point.x, point.y + 0.22)
		point.x = from_roll.x * roll.x - from_roll.y * roll.y
		point.y = from_roll.x * roll.y + from_roll.y * roll.x - 0.22
	if pitch is Vector2:
		var from_pitch := Vector2(point.y + 0.22, point.z)
		point.y = from_pitch.x * pitch.x - from_pitch.y * pitch.y - 0.22
		point.z = from_pitch.x * pitch.y + from_pitch.y * pitch.x
	return point


func _visible(from: Vector3, to: Vector3, van: CharacterBody3D, actor: CharacterBody3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [van.get_rid(), actor.get_rid()]
	return van.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var image := root.get_texture().get_image()
	return image.get_data() if image != null and image.get_size() == VIEW else PackedByteArray()


func _scan(a: PackedByteArray, b: PackedByteArray, local: Rect2i) -> Vector3i:
	var result := Vector3i.ZERO
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var at := i * channels
		var delta := maxi(absi(a[at] - b[at]), maxi(absi(a[at + 1] - b[at + 1]), absi(a[at + 2] - b[at + 2])))
		if delta == 0:
			continue
		var inside := local.has_point(Vector2i(i % VIEW.x, i / VIEW.x))
		result.x += int(inside)
		result.y += int(not inside)
		if inside:
			result.z = maxi(result.z, delta)
	return result
