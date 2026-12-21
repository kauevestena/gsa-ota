extends "res://tests/drive_loop_smoke.gd"
const Art := preload("res://street/street_vehicle_art.gd")
const MOVE_MARKS := [Vector3(-17.8, 0.90, -1.0), Vector3(17.8, 0.90, 22.0),
	Vector3(0, 0.96, 31.8), Vector3(10, 0.96, 31.8),
	Vector3(-13.7, 0.964, 23.0), Vector3(17.55, 0.90, 9.0)]
const VIEW := Vector2i(960, 540)
var _witness := {"shade": false, "sun": false}
var _census := "--census-only" in OS.get_cmdline_user_args()


func _run() -> void:
	var trial_node := Art.new().make_car(Art.Style.HATCHBACK, Color("#815c50"))
	var trial: ArrayMesh = trial_node.mesh
	trial_node.free()
	for mark: Vector3 in MOVE_MARKS:
		await _capture(mark, trial)
		if _witness.sun and _witness.shade:
			break
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not (_witness.sun and _witness.shade):
		return _fail("No accepted sun/shade pair from ordinary walking camera")
	print("GSA_PRIVATE_HATCH_MIRROR_FRAMING_PASS 2" if _census else "GSA_PRIVATE_HATCH_MIRROR_NATIVE_PASS 2")
	quit()


func _capture(mark: Vector3, trial: ArrayMesh) -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Title lost keyboard focus")
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var actor: CharacterBody3D = current_scene.get_node("Walker")
	var hatch: CharacterBody3D = current_scene.get_node("TrafficWest")
	var shell: MeshInstance3D = hatch.get_node("TrafficHatchback")
	var stock: ArrayMesh = shell.mesh
	if trial.get_aabb() != stock.get_aabb() or trial.get_faces().size() != stock.get_faces().size() + 48:
		_fail("Candidate differs from the live hatch silhouette bounds")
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
	for tick in range(1850):
		await physics_frame
		var side := signf(hatch.to_local(ball.global_position).x)
		var center := hatch.to_global(Vector3(0.88 * side, 0.352, -0.865))
		var distance := center.distance_to(ball.global_position)
		var inward := hatch.global_basis.z
		if distance < 6.0 or distance > 13.5 or inward.dot(center.direction_to(ball.global_position)) < 0.32:
			continue
		var crop := Rect2()
		var first := true
		var fully_in_front := true
		for x: float in [-0.953, 0.953]:
			for h: float in [0.299, 0.405]:
				var world := hatch.to_global(Vector3(x, h, -0.856))
				if ball.is_position_behind(world):
					fully_in_front = false
					continue
				var px := ball.unproject_position(world)
				crop = Rect2(px, Vector2.ONE) if first else crop.expand(px)
				first = false
		if first or not fully_in_front or crop.size.x < 12 or crop.size.y < 2 or not Rect2(Vector2.ZERO, VIEW).grow(-25).encloses(crop):
			continue
		if not _visible(center + inward * 0.005, ball.global_position, hatch, actor):
			continue
		var lit := inward.dot(sunlight) > 0.16 and _visible(center + inward * 0.012, center + sunlight * 50.0, hatch, actor)
		var group := "sun" if lit else "shade"
		if _witness[group]:
			continue
		var local := Rect2i(crop.grow(6))
		print("GSA_PRIVATE_HATCH_MIRROR_FRAMING ", JSON.stringify([group, tick, str(mark), roundf(distance * 100) / 100,
			roundf(inward.dot(sunlight) * 100) / 100, str(local)]))
		if _census:
			_witness[group] = true
			continue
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
		print("GSA_PRIVATE_HATCH_MIRROR_PIXELS ", JSON.stringify([group, evidence.x, evidence.y, evidence.z]))
		# The recessed glass must show up at gameplay scale.
		if evidence.x >= 8 and evidence.y == 0 and evidence.z >= 14:
			_witness[group] = true
		if _witness.sun and _witness.shade:
			break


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
