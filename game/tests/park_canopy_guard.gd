extends SceneTree
## Geometry and original keyboard receipts run headless; native mode adds matched renders.
const Candidate = preload("res://campaign/park_sprint_preview.gd")
const Records = preload("res://campaign/park_sprint_records.gd")
const Fixture := "res://tests/fixtures/park_sprint/controls.json"
const TREE_PAINTS := [Color("#615247"), Color("#596d51"), Color("#6d805a")]

# Stock construction, from bb4dc5aa82703eda67ff45453597087803854df6.
# Keep it in the test only, so the runtime can't accidentally select the stock path.
class Stock extends "res://campaign/park_sprint_preview.gd":
	func _prepare_tree_assets() -> void:
		pass

	func _tree(at: Vector3, scale: float) -> void:
		var trunk := _art._paint(Color("#615247"))
		var leaf_a := _art._paint(Color("#596d51"))
		var leaf_b := _art._paint(Color("#6d805a"))
		_art._tube(self, at, at + Vector3(0.12,3.3,0.08) * scale, 0.134 * scale, trunk)
		_art._round(self, at + Vector3(0.10,3.40,0.02) * scale,
			Vector3(1.72,1.27,1.48) * scale, leaf_a)
		_art._round(self, at + Vector3(-0.58,3.85,-0.22) * scale,
			Vector3(1.24,0.98,1.23) * scale, leaf_b)
		_art._round(self, at + Vector3(0.94,3.62,0.18) * scale,
			Vector3(1.14,0.90,1.11) * scale, leaf_a)

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string(Fixture))
	if not fixture is Dictionary or fixture.traces.size() != 2:
		return _fail("Missing original Park route fixture")
	var orphan_count := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var snapshots: Array = []
	var reports: Array = []
	var images := OS.get_cmdline_user_args().has("--park-canopies-native")
	var test_data := "user://park-canopies-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	for lane in 2:
		var scene: Node3D = Candidate.new() if lane == 1 else Stock.new()
		var receipt_path := test_data.path_join(str(lane))
		scene._records = Records.new(receipt_path)
		root.add_child(scene)
		snapshots.append(_meshes(scene))
		await physics_frame
		if images:
			if lane == 1 and not await _compare_in_world(scene):
				scene.free()
				return _fail("Park canopy render did not preserve the same view")
			scene.free()
			await process_frame
			continue
		var trace: Array = []
		for route: Dictionary in fixture.traces:
			if scene.rider.pose()[0] != -7.0 or scene.rider.score().state != "ready":
				return _fail("Retry did not return to the original grid")
			for cmd: Array in route.inputs:
				_key(KEY_W, cmd[1] == 1)
				_key(KEY_A, cmd[3] == 1)
				_key(KEY_D, cmd[3] == -1)
				_key(KEY_SPACE, cmd[2] == 1)
				for i in int(cmd[0]):
					await physics_frame
			for k in [KEY_A, KEY_D, KEY_W, KEY_SPACE]:
				_key(k, false)
			var score: Dictionary = scene.rider.score()
			for field in ["state", "medal", "gate", "samples", "stable"]:
				if score[field] != route.outcome[field]:
					return _fail("Unexpected Park route " + route.id + ": " + str(score))
			if absf(score.seconds - route.outcome.seconds) > 1e-7:
				return _fail("Unexpected finish time for " + route.id)
			var record := Records.new(receipt_path).best("bicycle")
			if (score.medal == "gold" and record != score.seconds) or (score.medal == "none" and record != INF):
				return _fail("Park best-time eligibility or disk reload changed")
			trace.append([route.id, score, scene._status.text, record])
			_key(KEY_R, true)
			await physics_frame
			_key(KEY_R, false)
		reports.append(trace)
		scene.free()
		await process_frame
	if snapshots[0].evidence != snapshots[1].evidence or (not images and reports[0] != reports[1]):
		return _fail("A mesh, draw setting, route result or visible readout changed")
	if snapshots[0].counts != [88, 88, 66] or snapshots[1].counts != [88, 23, 3]:
		return _fail("Expected 22 trees and only 23 mesh / 3 paint resources after sharing")
	if Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) != orphan_count:
		return _fail("Park canopy test left unparented scene nodes")
	if images:
		print("GSA_OTA_PARK_CANOPY_PIXELS_PASS 2")
	print("GSA_OTA_PARK_CANOPY_RESOURCES_PASS 88 23 3")
	quit()


func _meshes(scene: Node3D) -> Dictionary:
	var evidence: Array = []
	var meshes := {}
	var paints := {}
	var tree_parts := 0
	for node in scene.get_children():
		var part := node as MeshInstance3D
		if part == null:
			continue
		var paint := part.material_override as StandardMaterial3D
		var color: Color = paint.albedo_color
		evidence.append([part.transform, part.cast_shadow, color, paint.roughness,
			part.mesh.surface_get_arrays(0)])
		if color in TREE_PAINTS:
			tree_parts += 1
			meshes[part.mesh.get_instance_id()] = true
			paints[paint.get_instance_id()] = true
	return {"evidence": evidence, "counts": [tree_parts, meshes.size(), paints.size()]}


func _compare_in_world(scene: Node3D) -> bool:
	# Keep one world, camera, HUD and set of instances. Comparing separate
	# worlds mixes resource reuse with GPU instance and shadow allocation.
	var stock := Stock.new()
	stock._records = scene._records
	var isolation := SubViewport.new()
	isolation.own_world_3d = true
	isolation.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(isolation)
	isolation.add_child(stock)
	var stock_parts := _canopies(stock)
	var parts := _canopies(scene)
	if parts.size() != 88 or stock_parts.size() != parts.size():
		isolation.free()
		return false
	var original: Array = []
	var proposed: Array = []
	for i in parts.size():
		if stock_parts[i].transform != parts[i].transform:
			isolation.free()
			return false
		original.append([stock_parts[i].mesh, stock_parts[i].material_override])
		proposed.append([parts[i].mesh, parts[i].material_override])
	isolation.free()
	var grid_pose: Array = scene.rider.pose()
	for stage in 2:
		if stage == 1:
			_key(KEY_W, true)
			for tick in 67:
				await physics_frame
			_key(KEY_W, false)
			if absf(scene.rider.pose()[0] - grid_pose[0]) < 0.25:
				return false
		var moving := scene.is_physics_processing()
		scene.set_physics_process(false)
		var match_result := await _compare_frame(parts, original, proposed, stage)
		scene.set_physics_process(moving)
		if not match_result:
			return false
	return true


func _canopies(scene: Node3D) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for node in scene.get_children():
		if node is MeshInstance3D and node.material_override.albedo_color in TREE_PAINTS:
			result.append(node)
	return result


func _apply_parts(parts: Array[MeshInstance3D], materials: Array) -> void:
	for i in parts.size():
		parts[i].mesh = materials[i][0]
		parts[i].material_override = materials[i][1]


func _compare_frame(parts: Array[MeshInstance3D], original: Array, proposed: Array, stage: int) -> bool:
	_apply_parts(parts, original)
	var a := await _capture()
	_apply_parts(parts, proposed)
	var b := await _capture()
	_apply_parts(parts, original)
	var repeat := await _capture()
	for part in parts:
		part.hide()
	var hidden := await _capture()
	for part in parts:
		part.show()
	_apply_parts(parts, proposed)
	if a.size() != 960 * 540 * 4 or a.size() != b.size() or a.size() != repeat.size() or a.size() != hidden.size():
		printerr("Unexpected Park viewport size at stage ", stage)
		return false
	print("GSA_OTA_PARK_CANOPY_FRAME ", stage, " AA=", _mismatch(a, repeat),
		" AB=", _mismatch(a, b), " visible=", _mismatch(a, hidden))
	return a == repeat and a == b and a != hidden


func _mismatch(a: PackedByteArray, b: PackedByteArray) -> int:
	if a == b:
		return 0
	var count := 0
	for offset in range(0, a.size(), 4):
		if a[offset] != b[offset] or a[offset + 1] != b[offset + 1] \
				or a[offset + 2] != b[offset + 2] or a[offset + 3] != b[offset + 3]:
			count += 1
	return count


func _capture() -> PackedByteArray:
	for i in 3:
		await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.convert(Image.FORMAT_RGBA8)
	return frame.get_data()


func _key(code: Key, pressed: bool) -> void:
	if Input.is_physical_key_pressed(code) == pressed:
		return
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
