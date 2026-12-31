extends "res://tests/drive_loop_smoke.gd"
const Art := preload("res://street/street_vehicle_art.gd")
const MOVE_MARKS := [Vector3(-17.8, 0.90, -1.0), Vector3(17.8, 0.90, 22.0)]
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
var _census := "--census-only" in OS.get_cmdline_user_args()


class PaintedRearReference extends "res://street/street_vehicle_builder.gd":
	func _window(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
			outward: Vector3, inset: float, pane: Glass.Pane, mirror := false,
			side_insets := Vector2(-1.0, -1.0), compact_aft := 0,
			frame_paint := Color.TRANSPARENT, compact_post_end := 0, delivery_cowl := false) -> void:
		# Undo only the new sedan tint to match the preceding paint.
		var paint := Color.TRANSPARENT if pane == Glass.Pane.SIDE_REAR else frame_paint
		super._window(a, b, c, d, outward, inset, pane, mirror, side_insets,
			compact_aft, paint, compact_post_end, delivery_cowl)


const VIEW := Vector2i(960, 540)
var _witness := {"shade": false, "sun": false}


func _run() -> void:
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	var stock: ArrayMesh
	var trial: ArrayMesh
	for variant: bool in [false, true]:
		var paint := Color("#a58a4d") if variant else Color("#667782")
		var key := [Art.Style.SEDAN, paint, variant]
		var before: Array = PaintedRearReference.new()._surface_arrays(Art.Style.SEDAN, paint, variant)
		var after: Array = Art.new()._surface_arrays(Art.Style.SEDAN, paint, variant)
		if not bank.has(key) or var_to_bytes(bank[key]) != var_to_bytes(after) or not _scope(before, after):
			return _fail("Sedan paint changed geometry, other panes, or baked fleet data")
		if variant:
			var stock_node := Art._make_mesh_instance(before)
			var trial_node := Art._make_mesh_instance(after)
			stock = stock_node.mesh
			trial = trial_node.mesh
			stock_node.free()
			trial_node.free()
	print("GSA_OTA_SEDAN_REAR_SEAL_SCOPE_PASS 2")
	if _scope_only:
		quit()
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("The moving sedan comparison needs a renderer")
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
	print("GSA_OTA_SEDAN_REAR_SEAL_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_REAR_SEAL_NATIVE_PASS 2")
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
	var sedan: CharacterBody3D = current_scene.get_node("TrafficEast")
	var shell: MeshInstance3D = sedan.get_node("TrafficSedan")
	var live: ArrayMesh = shell.mesh
	if live.get_aabb() != trial.get_aabb() or live.get_faces() != trial.get_faces() \
			or var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(trial.surface_get_arrays(0)):
		_fail("Candidate differs from the live sedan silhouette bounds")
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
		var sign_x := signf(sedan.to_local(ball.global_position).x)
		var center := sedan.to_global(_posed_body(Vector3(sign_x * 0.69, 0.47, 0.65), shell))
		var distance := center.distance_to(ball.global_position)
		var outward := sedan.global_basis.x * sign_x
		if distance < 6.0 or distance > 14.5 or outward.dot(center.direction_to(ball.global_position)) < 0.32:
			continue
		var crop := Rect2()
		var first := true
		var fully_in_front := true
		for z: float in [0.10, 1.29]:
			for h: float in [0.274, 0.665]:
				var x := lerpf(0.764, 0.610, inverse_lerp(0.274, 0.665, h))
				var world := sedan.to_global(_posed_body(Vector3(sign_x * x, h, z), shell))
				if ball.is_position_behind(world):
					fully_in_front = false
					continue
				var px := ball.unproject_position(world)
				crop = Rect2(px, Vector2.ONE) if first else crop.expand(px)
				first = false
		if first or not fully_in_front or crop.size.x < 27 or crop.size.y < 5 or not Rect2(Vector2.ZERO, VIEW).grow(-25).encloses(crop):
			continue
		if not _visible(center + outward * 0.005, ball.global_position, sedan, actor):
			continue
		var lit := outward.dot(sunlight) > 0.16 and _visible(center + outward * 0.012, center + sunlight * 50.0, sedan, actor)
		var group := "sun" if lit else "shade"
		if _witness[group]:
			continue
		var local := Rect2i(crop.grow(6))
		print("GSA_OTA_SEDAN_REAR_SEAL_FRAMING ", JSON.stringify([group, tick, str(mark), roundf(distance * 100) / 100,
			roundf(outward.dot(sunlight) * 100) / 100, str(local)]))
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
		shell.mesh = live
		if a.is_empty() or b.size() != a.size() or a != aa:
			_fail("Stock A/A in the live route was not exact")
			return
		var evidence := _scan(a, b, local)
		print("GSA_OTA_SEDAN_REAR_SEAL_PIXELS ", JSON.stringify([group, evidence.x, evidence.y, evidence.z]))
		# The softened rear seal must read at gameplay scale.
		if evidence.x >= 8 and evidence.y == 0 and evidence.z >= 14:
			_witness[group] = true
		if _witness.sun and _witness.shade:
			break


func _scope(before: Array, after: Array) -> bool:
	var old_ids: PackedInt32Array = before[Mesh.ARRAY_INDEX]
	var new_ids: PackedInt32Array = after[Mesh.ARRAY_INDEX]
	if old_ids.size() != new_ids.size():
		return false
	var changed := Vector2i.ZERO
	for i in old_ids.size():
		var a := old_ids[i]
		var b := new_ids[i]
		for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if before[slot][a] != after[slot][b]:
				return false
		var old_color: Color = before[Mesh.ARRAY_COLOR][a]
		var new_color: Color = after[Mesh.ARRAY_COLOR][b]
		if old_color == new_color:
			continue
		var v: Vector3 = before[Mesh.ARRAY_VERTEX][a]
		if v.y <= 0.25 or v.y >= 0.671 or absf(v.x) <= 0.59 or absf(v.x) >= 0.79 \
				or v.z <= -0.04 or v.z >= 1.31 or old_color.a != 1.0 or new_color.a != 1.0 \
				or new_color.get_luminance() >= old_color.get_luminance():
			return false
		changed[int(v.x > 0.0)] += 1
	# The independent slim center post no longer changes with rear seal paint.
	return changed == Vector2i(12, 12)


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


func _visible(from: Vector3, to: Vector3, sedan: CharacterBody3D, actor: CharacterBody3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [sedan.get_rid(), actor.get_rid()]
	return sedan.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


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
