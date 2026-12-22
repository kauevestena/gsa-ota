extends "res://tests/sedan_rear_seal_smoke.gd"
const STOCK_PAINT := Color("#815c50")
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _native_diagnostics := {}
var _best_raster := {}
const SOUTH := [[KEY_S, 90], [KEY_NONE, 2280], [KEY_D, 125], [KEY_NONE, 2280], [KEY_D, 186], [KEY_NONE, 2280]]

class Stock extends "res://street/street_vehicle_builder.gd":
	func _compact_sill(sections: PackedVector3Array) -> void:
		# The compact's folded lower body sits below the door face, instead
		# of ending at the same high cutaway as a work van. Taper well before
		# the wheel openings and keep the fold inboard of the original skin.
		var stations := PackedFloat32Array([-0.81, -0.62, 0.62, 0.81])
		var drop := PackedFloat32Array([0.0, 0.135, 0.135, 0.0])
		var floor_edges: Array[PackedVector3Array] = []
		for side: float in [-1.0, 1.0]:
			var upper := PackedVector3Array()
			var lower := PackedVector3Array()
			var outward := Vector3.RIGHT * side
			for station in stations.size():
				var z := stations[station]
				var edge := _lower_edge(_profile(sections, z), z, side)
				upper.append(edge)
				lower.append(edge - Vector3.UP * drop[station] - outward * (0.273 * drop[station]))
			for i in range(stations.size() - 1):
				var top_a := _compact_lower_paint(upper[i].z, _rocker_dust(upper[i], _paint.darkened(0.11)),
					_rocker_dust(upper[i], Color("#9d8b73")))
				var top_b := _compact_lower_paint(upper[i + 1].z, _rocker_dust(upper[i + 1], _paint.darkened(0.11)),
					_rocker_dust(upper[i + 1], Color("#9d8b73")))
				var mid := top_a.lerp(top_b, 0.5)
				_triangle(upper[i], upper[i + 1], lower[i + 1], mid, outward,
					Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, mid.darkened(0.27))
				_triangle(lower[i + 1], lower[i], upper[i], mid.darkened(0.27), outward,
					Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, mid)
			floor_edges.append(lower)
		for i in range(stations.size() - 1):
			_quad(floor_edges[0][i], floor_edges[1][i], floor_edges[1][i + 1], floor_edges[0][i + 1],
				TRIM, Vector3.DOWN)



func _run() -> void:
	var key := [Art.Style.HATCHBACK, STOCK_PAINT, false]
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if bank.size() != 5 or not bank.has(key):
		return _fail("Asset packet did not load")
	var stock_mesh: ArrayMesh
	for k: Array in bank:
		var stock: Array = Stock.new()._surface_arrays(k[0], k[1], k[2])
		var actual: Array = bank[k]
		if var_to_bytes(actual) != var_to_bytes(Art.new()._surface_arrays(k[0], k[1], k[2])):
			return _fail("One exported bank surface changed relative to its authoring data")
		if k == key:
			if not _scope_sill(stock, actual): return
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
			or live.get_faces() != stock_mesh.get_faces() \
			or var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(expected.surface_get_arrays(0)):
		return _fail("The live traffic shell must match the exact baked candidate")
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
			var side := signf(car.to_local(camera.global_position).x)
			var out := car.global_basis.x * side
			var center := car.to_global(_posed_body(Vector3(side * .795, -.33, 0.0), shell))
			var d := camera.global_position.distance_to(center)
			if d < 5.5 or d > 13.0 or out.dot(center.direction_to(camera.global_position)) < .48: continue
			if out.dot(sun) <= .16 or not _visible(center+out*.008,camera.global_position,car,actor): continue
			var light := "sun" if _visible(center+out*.02,center+sun*44.0,car,actor) else "shade"
			var view := Rect2()
			for h in [-.425,-.13]:
				for z in [-.815,.815]:
					var x := side * lerpf(.758, .817, inverse_lerp(-.425, -.13, h))
					var world := car.to_global(_posed_body(Vector3(x,h,z),shell))
					if camera.is_position_behind(world): continue
					var p := camera.unproject_position(world)
					view = Rect2(p,Vector2.ONE) if view==Rect2() else view.expand(p)
			if not Rect2(Vector2.ZERO,VIEW).grow(-25).encloses(view) or view.size.x < 26 or view.size.y < 5:
				continue
			var score := view.size.x*view.size.y
			if not found.has(light) or found[light][0]<score:
				found[light]=[score,tick,side,d,view.size.x,view.size.y,out.dot(sun)]
			if not _census and not hit[light]:
				hit[light] = _native(shell, stock_mesh, live, Rect2i(view.grow(5.0)),
					[tick, light, side, d, view.size.x, view.size.y, out.dot(sun)])
			if hit.sun and hit.shade:
				break
		if command[0] != KEY_NONE: _key(command[0],false)
	RenderingServer.render_loop_enabled = true
	print("GSA_OTA_COMPACT_SILL_BLEND_FRAMING ", JSON.stringify(found))
	if _census:
		if found.size() != 2:
			return _fail("Need genuine sunlight and shade from paired normal routes")
	else:
		print("GSA_OTA_COMPACT_SILL_BLEND_DIAGNOSTICS ", JSON.stringify(_native_diagnostics))
		print("GSA_OTA_COMPACT_SILL_BLEND_BEST_RASTER ", JSON.stringify(_best_raster))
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
	print("GSA_OTA_COMPACT_SILL_BLEND_FRAMING_PASS 2" if _census else "GSA_OTA_COMPACT_SILL_BLEND_NATIVE_PASS 2")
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
		var name := _out.path_join("compact-sill-blend-" + str(witness[1]))
		if Image.create_from_data(VIEW.x, VIEW.y, false, format, a).save_png(name + "-before.png") != OK 				or Image.create_from_data(VIEW.x, VIEW.y, false, format, b).save_png(name + "-after.png") != OK:
			return false
	witness.append_array([change.x, change.y, change.z])
	print("GSA_OTA_COMPACT_SILL_BLEND_RASTER ", JSON.stringify(witness))
	return true


func _scope_sill(before: Array, after: Array) -> bool:
	var old_ids: PackedInt32Array = before[Mesh.ARRAY_INDEX]
	var new_ids: PackedInt32Array = after[Mesh.ARRAY_INDEX]
	if old_ids.size() != new_ids.size():
		_fail("Triangle count changed")
		return false
	var changed := Vector2i.ZERO
	var lower := Vector2i.ZERO
	var low := Vector3(INF,INF,INF)
	var high := Vector3(-INF,-INF,-INF)
	for i in old_ids.size():
		var a := old_ids[i]
		var b := new_ids[i]
		for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
			if before[slot][a] != after[slot][b]:
				_fail("Geometry or shader input changed")
				return false
		if before[Mesh.ARRAY_COLOR][a].a != after[Mesh.ARRAY_COLOR][b].a:
			_fail("The sill must not change a shader light mask")
			return false
		if before[Mesh.ARRAY_COLOR][a] == after[Mesh.ARRAY_COLOR][b]: continue
		var v: Vector3 = before[Mesh.ARRAY_VERTEX][a]
		low=low.min(v.abs())
		high=high.max(v.abs())
		if absf(v.x) < .70 or absf(v.x) > .87 or absf(v.z) > .811 or v.y > -.10 or v.y < -.43:
			_fail("The pressed sill paint crossed an original panel boundary")
			return false
		changed[int(v.x>0.0)] += 1
		if v.y < -0.34:
			lower[int(v.x > 0.0)] += 1
	print("GSA_OTA_COMPACT_SILL_BLEND_SCOPE ",JSON.stringify([changed.x,changed.y,str(low),str(high),lower.x,lower.y]))
	if changed != Vector2i(9,9) or lower != Vector2i(5,5):
		_fail("Only the original five lower and four upper sill corners per side may change")
		return false
	return true
