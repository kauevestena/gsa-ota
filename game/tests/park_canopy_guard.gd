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
	var snapshots: Array = []
	var reports: Array = []
	var canvas: Array = []
	var no_trees: PackedByteArray
	var images := OS.get_cmdline_user_args().has("--park-canopies-native")
	var test_data := "user://park-canopies-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	for lane in range(3 if images else 2):
		var scene: Node3D = Candidate.new() if lane == 1 else Stock.new()
		var receipt_path := test_data.path_join(str(lane))
		scene._records = Records.new(receipt_path)
		root.add_child(scene)
		snapshots.append(_meshes(scene))
		await physics_frame
		if images:
			var starting_frame := await _capture(scene)
			await physics_frame
			_key(KEY_W, true)
			for i in 67:
				await physics_frame
			_key(KEY_W, false)
			var moving_frame := await _capture(scene)
			canvas.append([starting_frame, moving_frame])
			if lane == 2:
				for part in scene.get_children():
					if part is MeshInstance3D and part.material_override.albedo_color in TREE_PAINTS:
						part.hide()
				no_trees = await _capture(scene)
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
	if images:
		for frame in 2:
			if canvas[0][frame].size() != 960 * 540 * 4:
				return _fail("Expected a 960×540 RGBA viewport")
			if canvas[0][frame] != canvas[2][frame] or canvas[0][frame] != canvas[1][frame]:
				return _fail("Stock repeat or candidate frame differed at stage " + str(frame))
		if canvas[0][0] == canvas[0][1] or no_trees == canvas[2][1]:
			return _fail("The tested camera did not move or could not see the trees")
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


func _capture(scene: Node3D) -> PackedByteArray:
	scene.set_physics_process(false)
	for i in 3:
		await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.convert(Image.FORMAT_RGBA8)
	scene.set_physics_process(true)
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
