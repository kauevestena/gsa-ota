extends "res://tests/sedan_rear_seal_smoke.gd"
## Compare the rim-border shading, not a changed wheel or a detached model.

class Stock extends "res://street/street_vehicle_builder.gd":
	func _sedan_tire_flank(points: Array[Vector3], _row: int, stock: Color, normal: Vector3) -> void:
		_quad(points[0], points[1], points[2], points[3], stock, normal)


func _run() -> void:
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if bank.size() != 5:
		return _fail("Expected five exact fleet presets")
	var stock: ArrayMesh
	var trial: ArrayMesh
	for key: Array in bank:
		var before: Array = Stock.new()._surface_arrays(key[0], key[1], key[2])
		var after: Array = bank[key]
		if var_to_bytes(after) != var_to_bytes(Art.new()._surface_arrays(key[0], key[1], key[2])):
			return _fail("Baked wheel must use the exact procedural mesh")
		if key[0] == Art.Style.SEDAN:
			if not _rubber_scope(before, after):
				return _fail("Sedan paint changed non-rubber triangles, wheel geometry or atlas")
			if key[2]:
				var a := Art._make_mesh_instance(before)
				var b := Art._make_mesh_instance(after)
				stock = a.mesh
				trial = b.mesh
				a.free()
				b.free()
		elif var_to_bytes(after) != var_to_bytes(before):
			return _fail("Another model changed")
	print("GSA_OTA_SEDAN_TIRE_FLANK_SCOPE_PASS 2")
	if _scope_only:
		quit(0)
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("Native tire comparison requires a renderer")
	var good := await _ordinary_wheels(stock, trial)
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	if not good:
		return _fail("Both sun and actual shade wheel frames must resolve")
	print("GSA_OTA_SEDAN_TIRE_FLANK_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_TIRE_FLANK_NATIVE_PASS 2")
	quit(0)


func _rubber_scope(before: Array, after: Array) -> bool:
	var ai: PackedInt32Array = before[Mesh.ARRAY_INDEX]
	var bi: PackedInt32Array = after[Mesh.ARRAY_INDEX]
	if ai.size() != bi.size():
		return false
	var count := [0, 0, 0, 0]
	for i in ai.size():
		var a := ai[i]
		var b := bi[i]
		for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if before[slot][a] != after[slot][b]:
				return false
		if before[Mesh.ARRAY_COLOR][a] == after[Mesh.ARRAY_COLOR][b]:
			continue
		var v: Vector3 = after[Mesh.ARRAY_VERTEX][b]
		var axle := 1.2 if v.z > 0.0 else -1.2
		var radius := Vector2(v.y - Art.HUB_Y, v.z - axle).length()
		if absf(v.x) < 0.891 or absf(v.x) > 0.942 or radius < 0.173 or radius > 0.341 \
				or after[Mesh.ARRAY_TEX_UV][b] != Art.Glass.SOLID_UV or after[Mesh.ARRAY_COLOR][b].a != 1.0:
			return false
		count[2 * int(v.x > 0.0) + int(axle > 0.0)] += 1
	return count[0] > 40 and count[0] == count[1] and count[1] == count[2] and count[2] == count[3]


func _ordinary_wheels(stock: ArrayMesh, trial: ArrayMesh) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return false
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var car := current_scene.get_node("TrafficEast") as CharacterBody3D
	var actor := current_scene.get_node("Walker") as CharacterBody3D
	var shell := car.get_node("TrafficSedan") as MeshInstance3D
	var camera := root.get_camera_3d()
	var live := shell.mesh as ArrayMesh
	if var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(trial.surface_get_arrays(0)):
		return false
	var sun := Vector3.ZERO
	for child in current_scene.get_children():
		if child is DirectionalLight3D and child.shadow_enabled:
			sun = child.global_basis.z
			break
	if sun == Vector3.ZERO:
		return false
	RenderingServer.render_loop_enabled = false
	# Cross to the southern sidewalk and look back at the original traffic lane.
	_key(KEY_S, true)
	for step in 133:
		await physics_frame
	_key(KEY_S, false)
	_key(KEY_W, true)
	for step in 4:
		await physics_frame
	_key(KEY_W, false)
	for step in 30:
		await physics_frame
	var last := car.global_position
	var counts := [0, 0, 0, 0, 0]
	var hit := {"sun": false, "shade": false}
	for tick in 3200:
		await physics_frame
		var speed := last.distance_to(car.global_position) * 60.0
		last = car.global_position
		if speed < 0.25 or not actor.is_on_floor() or root.get_camera_3d() != camera:
			continue
		var side := signf(shell.to_local(camera.global_position).x)
		var outward := shell.global_basis.x * side
		var point := shell.to_global(Vector3(side * 0.951, Art.HUB_Y, 1.2))
		var distance := point.distance_to(camera.global_position)
		if distance < 5.0 or distance > 11.5:
			continue
		counts[0] += 1
		if outward.dot(point.direction_to(camera.global_position)) < 0.40:
			continue
		counts[1] += 1
		if not _visible(point + Vector3.UP * 0.03, camera.global_position, car, actor):
			continue
		counts[2] += 1
		if outward.dot(sun) < 0.15:
			continue
		counts[3] += 1
		var lit := _visible(point, point + sun * 45.0, car, actor)
		var group := "sun" if lit else "shade"
		if hit[group]:
			continue
		var crops: Array[Rect2i] = []
		for s: float in [-1.0, 1.0]:
			for axle: float in [-1.2, 1.2]:
				var crop := Rect2()
				# Bound steering yaw from the front spindle; no sprung lean or pitch on tires.
				for x: float in [0.54, 1.16]:
					for y: float in [-0.68, 0.02]:
						for z: float in [axle - 0.43, axle + 0.43]:
							var p := shell.to_global(Vector3(s * x, y, z))
							if camera.is_position_behind(p):
								return false
							var screen := camera.unproject_position(p)
							crop = Rect2(screen, Vector2.ONE) if crop == Rect2() else crop.expand(screen)
				crops.append(Rect2i(crop.grow(3)))
		counts[4] += 1
		if not Rect2(Vector2.ZERO, VIEW).grow(-8).encloses(Rect2(crops[1 if side < 0.0 else 3])):
			continue
		if _census:
			print("GSA_OTA_SEDAN_TIRE_FLANK_FRAME ", JSON.stringify([tick, group, distance, outward.dot(sun), lit]))
			hit[group] = true
		else:
			shell.mesh = stock
			var a := _pixels()
			shell.mesh = live
			var b := _pixels()
			shell.mesh = stock
			var aa := _pixels()
			shell.mesh = live
			if a.is_empty() or a.size() != b.size() or a != aa:
				return false
			var diff := _wheel_diff(a, b, crops)
			if diff.y != 0:
				printerr("Changed pixels outside the tire crops: ", diff)
				return false
			if diff.x >= 24 and diff.z >= 7:
				print("GSA_OTA_SEDAN_TIRE_FLANK_RASTER ", JSON.stringify([tick, group, distance, lit, diff.x, diff.z]))
				hit[group] = true
		if hit.sun and hit.shade:
			return true
	print("GSA_OTA_SEDAN_TIRE_FLANK_CANDIDATES ", counts)
	return false


func _wheel_diff(a: PackedByteArray, b: PackedByteArray, crops: Array[Rect2i]) -> Vector3i:
	var result := Vector3i.ZERO
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var at := i * channels
		var delta := maxi(absi(a[at] - b[at]), maxi(absi(a[at + 1] - b[at + 1]), absi(a[at + 2] - b[at + 2])))
		if delta == 0:
			continue
		var pt := Vector2i(i % VIEW.x, i / VIEW.x)
		var inside := false
		for region in crops:
			if region.has_point(pt):
				inside = true
				break
		result.x += int(inside)
		result.y += int(not inside)
		if inside:
			result.z = maxi(result.z, delta)
	return result
