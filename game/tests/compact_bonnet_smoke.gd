extends "res://tests/sedan_rear_seal_smoke.gd"
# Moving compact wheels add 4 × 2 × 8 faces to both references.
const COMPACT_WHEEL_TRIANGLES := 64
const STOCK_PAINT := Color("#815c50")
var _seal := "--windshield-seal" in OS.get_cmdline_user_args()
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _native_diagnostics := {}
var _best_raster := {}
const SOUTH := [[KEY_S, 90], [KEY_NONE, 2280], [KEY_D, 125], [KEY_NONE, 2280], [KEY_D, 186], [KEY_NONE, 2280]]

class Stock extends "res://street/street_vehicle_builder.gd":
	func _compact_bonnet(a: Vector3, b: Vector3, ca: Vector3, cb: Vector3, _nose: float) -> void:
		_paint_quad(a, b, cb, ca, _paint.lightened(0.062), Vector3.UP)


class StockSeal extends "res://street/street_vehicle_builder.gd":
	func _compact_front_glass_rim(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
			lower_a: Vector3, lower_b: Vector3, upper_a: Vector3, upper_b: Vector3,
			outward: Vector3, rim_paint: Color) -> void:
		_quad(a, b, lower_b, lower_a, TRIM, outward)
		_quad(a, lower_a, upper_a, d, rim_paint, outward)
		_quad(lower_b, b, c, upper_b, rim_paint, outward)
		_quad(upper_a, upper_b, c, d, rim_paint.lightened(0.047), outward)


func _run() -> void:
	var key := [Art.Style.HATCHBACK, STOCK_PAINT, false]
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if bank.size() != 5 or not bank.has(key):
		return _fail("Asset packet did not load")
	var stock_mesh: ArrayMesh
	for k: Array in bank:
		var baseline: Art = StockSeal.new() if _seal else Stock.new()
		var stock: Array = baseline._surface_arrays(k[0], k[1], k[2])
		var actual: Array = bank[k]
		if var_to_bytes(actual) != var_to_bytes(Art.new()._surface_arrays(k[0], k[1], k[2])):
			return _fail("One exported bank surface changed relative to its authoring data")
		if k == key:
			if _seal:
				if not _scope_front_seal(stock, actual): return
			elif not _scope_bonnet(stock, actual): return
			var temp := Art._make_mesh_instance(stock)
			stock_mesh = temp.mesh
			temp.free()
		elif var_to_bytes(stock) != var_to_bytes(actual):
			return _fail("A noncompact vehicle changed")
	if _scope_only:
		quit()
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("Native witness requires a renderer")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Original keyboard entry disabled")
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	await scene_changed
	var actor := current_scene.get_node("Walker") as CharacterBody3D
	var car := current_scene.get_node("TrafficWest") as CharacterBody3D
	var shell := car.get_node("TrafficHatchback") as MeshInstance3D
	var camera := root.get_camera_3d()
	var live := shell.mesh as ArrayMesh
	var expected_node := Art._make_mesh_instance(bank[key])
	var expected := expected_node.mesh as ArrayMesh
	expected_node.free()
	if stock_mesh == null or live == null or live.get_aabb() != stock_mesh.get_aabb() \
			or var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(expected.surface_get_arrays(0)):
		return _fail("The live traffic shell must match the exact baked candidate")
	var collision: Array = _shape_signature(car)
	if collision.size() != 1 or collision[0][4] != Vector3(1.73, 1.24, 3.82):
		return _fail("Street traffic must retain its stock box collision shape")
	var sun := Vector3.ZERO
	for lamp in current_scene.get_children():
		if lamp is DirectionalLight3D and lamp.shadow_enabled: sun = lamp.global_basis.z
	var last := car.global_position
	var found := {}
	var hit := {"sun": false, "shade": false}
	var tick := 0
	RenderingServer.render_loop_enabled = false
	for command: Array in SOUTH:
		if hit.sun and hit.shade:
			break
		if command[0] != KEY_NONE: _key(command[0],true)
		for _i in command[1]:
			await physics_frame
			tick += 1
			var moved := car.global_position.distance_to(last)
			last = car.global_position
			if tick % 3 or moved * 60.0 < .5 or not actor.is_on_floor(): continue
			var eye := car.to_local(camera.global_position)
			if eye.z > -2.0 or absf(eye.x) < 0.55:
				continue
			var side := signf(eye.x)
			var out := car.global_basis * Vector3(0.0, 0.67, -0.74).normalized() if _seal else car.global_basis.y
			var subject := Vector3(0.0, 0.52, -0.86) if _seal else Vector3(0.0, 0.24, -1.40)
			var center := car.to_global(_posed_body(subject, shell))
			var d := camera.global_position.distance_to(center)
			if d < 4.0 or d > 11.0 or out.dot(center.direction_to(camera.global_position)) < 0.095: continue
			if out.dot(sun) <= 0.16 or not _visible(center + out * 0.025, camera.global_position, car, actor): continue
			var light := "sun" if _visible(center + out * 0.025, center + sun * 44.0, car, actor) else "shade"
			var view := Rect2()
			var xs: Array = [-0.745, 0.745] if _seal else [-0.86, 0.86]
			var ys: Array = [0.265, 0.744] if _seal else [0.137, 0.307]
			var zs: Array = [-1.084, -0.655] if _seal else [-1.861, -0.879]
			for x: float in xs:
				for y: float in ys:
					for z: float in zs:
						var world := car.to_global(_posed_body(Vector3(x, y, z), shell))
						if camera.is_position_behind(world): continue
						var projected := camera.unproject_position(world)
						view = Rect2(projected, Vector2.ONE) if view == Rect2() else view.expand(projected)
			if not Rect2(Vector2.ZERO, VIEW).grow(-25).encloses(view) or view.size.x < 18 or view.size.y < 7:
				continue
			var score := view.size.x * view.size.y
			if not found.has(light) or found[light][0] < score:
				found[light] = [score, tick, side, d, view.size.x, view.size.y, out.dot(sun)]
			if not _census and not hit[light]:
				hit[light] = _native(shell, stock_mesh, live, Rect2i(view.grow(4.0)),
					[tick, light, side, d, view.size.x, view.size.y, out.dot(sun)])
			if hit.sun and hit.shade:
				break
		if command[0] != KEY_NONE: _key(command[0],false)
	RenderingServer.render_loop_enabled = true
	if _shape_signature(car) != collision:
		return _fail("The comparative route changed the live traffic collision shapes")
	print("GSA_OTA_COMPACT_BONNET_FRAMING ", JSON.stringify(found))
	if _census:
		if found.size() != 2:
			return _fail("Need genuine sunlight and shade from paired normal routes")
	else:
		print("GSA_OTA_COMPACT_BONNET_DIAGNOSTICS ", JSON.stringify(_native_diagnostics))
		print("GSA_OTA_COMPACT_BONNET_BEST_RASTER ", JSON.stringify(_best_raster))
		if not hit.sun or not hit.shade:
			return _fail("Need both native before/after frames with stable A/A")
		var audio := actor._footsteps as AudioStreamPlayer3D
		var deadline := Time.get_ticks_msec() + 800
		while audio.playing and Time.get_ticks_msec() < deadline:
			OS.delay_msec(4)
			await process_frame
		if audio.playing:
			return _fail("Final footstep did not finish")
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	if _seal:
		print("GSA_OTA_COMPACT_FRONT_SEAL_FRAMING_PASS 2" if _census else "GSA_OTA_COMPACT_FRONT_SEAL_NATIVE_PASS 2")
	else:
		print("GSA_OTA_COMPACT_BONNET_FRAMING_PASS 2" if _census else "GSA_OTA_COMPACT_BONNET_NATIVE_PASS 2")
	quit()


func _native(shell: MeshInstance3D, stock: ArrayMesh, live: ArrayMesh, crop: Rect2i, witness: Array) -> bool:
	shell.mesh = stock
	var a := _pixels()
	shell.mesh = live
	var b := _pixels()
	shell.mesh = stock
	var aa := _pixels()
	shell.mesh = live
	var light: String = witness[1]
	if not _native_diagnostics.has(light):
		_native_diagnostics[light] = [0,0,0,0,0]
	var stats: Array = _native_diagnostics[light]
	stats[0] += 1
	if a.is_empty() or a.size() != b.size() or a.size() != aa.size():
		stats[1] += 1
		return false
	if a != aa:
		stats[2] += 1
		return false
	var change := _scan(a, b, crop)
	var rank := change.x if change.y == 0 else -change.y
	if not _best_raster.has(light) or rank > _best_raster[light][0]:
		_best_raster[light] = [rank, witness, str(change), str(crop)]
	if change.y != 0:
		stats[3] += 1
	if change.x < 12 or change.z < 5:
		stats[4] += 1
	if change.x < 12 or change.y != 0 or change.z < 5:
		return false
	if not _out.is_empty():
		var stride := a.size() / (VIEW.x * VIEW.y)
		var format := Image.FORMAT_RGB8 if stride == 3 else Image.FORMAT_RGBA8
		var name := _out.path_join(("compact-front-seal-" if _seal else "compact-bonnet-") + str(witness[1]))
		if Image.create_from_data(VIEW.x, VIEW.y, false, format, a).save_png(name + "-before.png") != OK 				or Image.create_from_data(VIEW.x, VIEW.y, false, format, b).save_png(name + "-after.png") != OK:
			return false
	witness.append_array([change.x, change.y, change.z])
	print("GSA_OTA_COMPACT_FRONT_SEAL_RASTER " if _seal else "GSA_OTA_COMPACT_BONNET_RASTER ", JSON.stringify(witness))
	return true


func _scope_bonnet(before: Array, after: Array) -> bool:
	var a: PackedInt32Array = before[Mesh.ARRAY_INDEX]
	var b: PackedInt32Array = after[Mesh.ARRAY_INDEX]
	if a.size() != b.size() or a.size() != 3 * (916 + COMPACT_WHEEL_TRIANGLES + 8):
		_fail("The bonnet must preserve compact triangle count")
		return false
	var changed := 0
	var lifted := 0
	var rise := 0.0
	for k in a.size():
		var i: int = a[k]
		var j: int = b[k]
		var p: Vector3 = before[Mesh.ARRAY_VERTEX][i]
		var q: Vector3 = after[Mesh.ARRAY_VERTEX][j]
		for channel in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if before[channel][i] != after[channel][j]:
				_fail("Hood texture or sprung/rolling scope changed")
				return false
		if p == q and before[Mesh.ARRAY_NORMAL][i] == after[Mesh.ARRAY_NORMAL][j] and before[Mesh.ARRAY_COLOR][i] == after[Mesh.ARRAY_COLOR][j]:
			continue
		changed += 1
		if p.z < -1.861 or p.z > -0.879 or p.y <= 0.14 or p.x != q.x or p.z != q.z or q.y < p.y:
			_fail("Compact hood changed an unrelated vertex")
			return false
		if p.y < q.y:
			if not is_zero_approx(q.x):
				_fail("The original outer shoulder moved")
				return false
			lifted += 1
			rise = maxf(rise, q.y - p.y)
	if changed != 96 or lifted != 30 or not is_equal_approx(rise, 0.028):
		_fail("Missing the bounded broad hood pressing")
		return false
	print("GSA_OTA_COMPACT_BONNET_SCOPE_PASS 96 988")
	return true


func _scope_front_seal(before: Array, after: Array) -> bool:
	# Both references retain the same twelve parked-wiper triangles.
	if before[Mesh.ARRAY_INDEX].size() != (890 + 12 + 8 + COMPACT_WHEEL_TRIANGLES + 8) * 3 or after[Mesh.ARRAY_INDEX].size() != (896 + 12 + 8 + COMPACT_WHEEL_TRIANGLES + 8) * 3:
		_fail("The seal must subdivide only six existing rim triangles")
		return false
	var a := _tri_signatures(before)
	var b := _tri_signatures(after)
	var cut: Array = []
	var replacement: Array = []
	for tri in a:
		if not b.has(tri):
			cut.append(tri)
		elif a[tri] != b[tri]:
			_fail("An unchanged triangle has a different multiplicity")
			return false
	for tri in b:
		if not a.has(tri):
			replacement.append(tri)
	if cut.size() != 6 or replacement.size() != 12:
		_fail("The compact scope must be six replaced and twelve new triangles")
		return false
	var original := _rim_area(cut)
	var covered := _rim_area(replacement)
	if original <= 0.0 or covered <= 0.0 or not is_equal_approx(original, covered):
		_fail("The modified glazing rim does not exactly cover the old front plane")
		return false
	print("GSA_OTA_COMPACT_FRONT_SEAL_SCOPE_PASS 6 12")
	return true


func _tri_signatures(mesh: Array) -> Dictionary:
	var indices: PackedInt32Array = mesh[Mesh.ARRAY_INDEX]
	var signature := {}
	for offset in range(0, indices.size(), 3):
		var tri := []
		for i in range(offset, offset + 3):
			var k := indices[i]
			var corner := []
			for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				corner.append(mesh[channel][k])
			tri.append(corner)
		var key := var_to_bytes(tri)
		signature[key] = int(signature.get(key, 0)) + 1
	return signature


func _rim_area(triangles: Array) -> float:
	var area := 0.0
	for bytes: PackedByteArray in triangles:
		var tri: Array = bytes_to_var(bytes)
		var normal: Vector3 = tri[0][1]
		if normal.y <= 0.60 or normal.z >= -0.65:
			return -1.0
		for corner: Array in tri:
			var v: Vector3 = corner[0]
			if absf(v.x) > 0.735 or v.y < 0.269 or v.y > 0.740 or v.z < -1.0801 or v.z > -0.6599 \
					or absf((v.z + 1.08) * 0.469 - (v.y - 0.27) * 0.42) >= 0.00001 \
					or corner[3] != Art.Glass.SOLID_UV or corner[4] != Vector2.RIGHT:
				return -1.0
		var x: Vector3 = tri[1][0] - tri[0][0]
		var y: Vector3 = tri[2][0] - tri[0][0]
		area += x.cross(y).length() * 0.5
	return area


func _shape_signature(car: Node3D) -> Array:
	var result: Array = []
	for node: CollisionShape3D in car.find_children("*", "CollisionShape3D", true, false):
		if node.shape is BoxShape3D:
			result.append([node.get_instance_id(), node.shape.get_instance_id(), node.transform,
				node.disabled, node.shape.size])
	return result
