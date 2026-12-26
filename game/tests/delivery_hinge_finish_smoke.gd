extends "res://tests/delivery_plate_pocket_smoke.gd"
## Rear barn-door hardware, same triangles/UVs and light tags.
class Stock extends "res://street/street_vehicle_builder.gd":
	func _init() -> void:
		delivery_hinge_finish = false


var _stock: ArrayMesh
var _live: ArrayMesh
var _shell: MeshInstance3D
var _van: CharacterBody3D
var _actor: CharacterBody3D
var _camera: Camera3D
var _sun: Vector3
var _last := Vector3.ZERO
var _tick := 0
var _census := "--census-only" in OS.get_cmdline_user_args()
var _groups := {"sun": false, "shade": false}
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")


func _run() -> void:
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if bank.size() != 5:
		return _fail("Expected five baked stock fleet variants")
	for key: Array in bank:
		var before := Stock.new()._surface_arrays(key[0], key[1], key[2])
		var after: Array = bank[key]
		if var_to_bytes(after) != var_to_bytes(Art.new()._surface_arrays(key[0], key[1], key[2])):
			return _fail("Fleet pack differs from the original generator")
		if key[0] != Art.Style.DELIVERY:
			if var_to_bytes(before) != var_to_bytes(after):
				return _fail("An unrelated vehicle changed")
			continue
		if not _exact_scope(before, after):
			return _fail("Rear hinge altered another material, tag or geometry")
		var expected_stock := Art._make_mesh_instance(before)
		_stock = expected_stock.mesh
		expected_stock.free()
	if _stock == null:
		return _fail("The stock van is absent")
	print("GSA_OTA_DELIVERY_HINGE_SCOPE_PASS 48 4")
	if _geometry_only:
		quit()
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("Native hinge comparison needs a renderer")
	root.size = VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	_camera = root.get_camera_3d()
	_van = current_scene.get_node("TrafficDockVan")
	_shell = _van.get_node("TrafficDelivery")
	_live = _shell.mesh
	_actor = current_scene.get_node("SurveyCar")
	if _live.get_faces() != _stock.get_faces():
		return _fail("The live moving van has different geometry")
	for node in current_scene.get_children():
		if node is DirectionalLight3D and node.shadow_enabled:
			_sun = node.global_basis.z
			break
	if _sun == Vector3.ZERO:
		return _fail("No baked-independent Street sun")
	RenderingServer.render_loop_enabled = false
	_key(KEY_E, true)
	for frame in 4:
		await physics_frame
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, _actor):
		return _fail("Could not board survey car using the normal E key")
	_last = _van.global_position
	for lap in 2:
		for mark: Vector2 in ROUTE:
			if not await _drive_toward(_actor, mark):
				return _fail("Could not follow the stock survey route")
			if _groups.sun and _groups.shade:
				break
		if _groups.sun and _groups.shade:
			break
	for code: Key in [KEY_W, KEY_A, KEY_D]:
		_key(code, false)
	_shell.mesh = _live
	_stock = null
	_live = null
	# Follow the normal survey review shutdown: stop driving and go back
	# through Title. Do not quit while the native vehicle loops are still
	# retiring their audio-server playback references.
	_key(KEY_SPACE, true)
	for i in 85:
		await physics_frame
	_key(KEY_SPACE, false)
	if absf((_actor as SurveyCar).speed) > 0.1:
		return _fail("The survey car did not stop before leaving Street")
	RenderingServer.render_loop_enabled = true
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)
	if current_scene == null or current_scene.scene_file_path != "res://Title.tscn":
		return _fail("The normal exit did not return to Title")
	if not _census:
		await RenderingServer.frame_post_draw
		var quiet_until := Time.get_ticks_msec() + 180
		while Time.get_ticks_msec() < quiet_until:
			await process_frame
	for i in 4:
		await process_frame
	if is_instance_valid(_actor) or is_instance_valid(_van) or is_instance_valid(_shell):
		return _fail("Street retained the review actors after the normal exit")
	print("GSA_OTA_DELIVERY_HINGE_NORMAL_EXIT_PASS")
	if not _groups.sun or not _groups.shade:
		return _fail("Need natural moving hinge views in sun and shade: " + str(_groups))
	print("GSA_OTA_DELIVERY_HINGE_FRAMING_PASS 2" if _census else "GSA_OTA_DELIVERY_HINGE_NATIVE_PASS 2")
	quit()


func _exact_scope(a: Array, b: Array) -> bool:
	var old: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var new: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	if old.size() != new.size():
		return false
	var counts := [[0,0],[0,0],[0,0],[0,0]]
	for i in old.size():
		for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if a[slot][old[i]] != b[slot][new[i]]:
				return false
		var before: Color = a[Mesh.ARRAY_COLOR][old[i]]
		var after: Color = b[Mesh.ARRAY_COLOR][new[i]]
		if before == after:
			continue
		var tag: Vector2 = b[Mesh.ARRAY_TEX_UV2][new[i]]
		var point: Vector3 = b[Mesh.ARRAY_VERTEX][new[i]]
		var lower := point.y >= .332 and point.y <= .380 and absf(point.x) >= .474 and absf(point.x) <= .580 and point.z >= 1.769 and point.z <= 1.780
		var upper := point.y >= .701 and point.y <= .749 and absf(point.x) >= .585 and absf(point.x) <= .688 and point.z >= 1.739 and point.z <= 1.749
		if before.a != after.a or after.a != 1.0 or tag != Art.SHELL_TAG or not (lower or upper):
			return false
		var group := (2 if point.x < 0.0 else 0) + int(upper)
		if before == Color("#404943"):
			counts[group][0] += 1
		elif before == Color("#535c54") or before == Color("#8a8b76"):
			counts[group][1] += 1
		else:
			return false
	print("HINGE_COUNTS ",counts)
	return counts == [[6,6],[6,6],[6,6],[6,6]]


func _drive_toward(car: SurveyCar, target: Vector2) -> bool:
	for frame in 720:
		var d := target - Vector2(car.position.x, car.position.z)
		if d.length_squared() < 5.76:
			return true
		var error := angle_difference(car.rotation.y, atan2(-d.x, -d.y))
		_key(KEY_A, error > 0.08)
		_key(KEY_D, error < -0.08)
		var limit := 4.8 if absf(error) > 0.22 else 7.1
		_key(KEY_W, car.speed < limit)
		_key(KEY_SPACE, car.speed > limit + 0.8)
		var at := car.position
		await physics_frame
		_distance_m += car.position.distance_to(at)
		_tick += 1
		_sample()
		if _groups.sun and _groups.shade:
			return true
	return false


func _sample() -> void:
	var speed := _last.distance_to(_van.global_position) * 60.0
	_last = _van.global_position
	if speed < 0.7:
		return
	var outward := _van.global_basis.z
	var center := _van.to_global(_posed_body(Vector3(0.0, 0.54, 1.76), _shell))
	var distance := center.distance_to(_camera.global_position)
	if distance < 5.0 or distance > 13.5 or outward.dot(center.direction_to(_camera.global_position)) < 0.34 			or not _visible(center + outward * 0.02, _camera.global_position, _van, _actor):
		return
	var group := "sun" if outward.dot(_sun) > 0.16 and _visible(center + outward * 0.02,center + _sun * 40.0,_van,_actor) else "shade"
	if _groups[group]:
		return
	var masks: Array[Rect2i] = []
	var union := Rect2()
	for side: float in [-1.0,1.0]:
		for box in [AABB(Vector3(.473,.331,1.768),Vector3(.109,.050,.012)), AABB(Vector3(.584,.700,1.738),Vector3(.105,.050,.012))]:
			var crop := Rect2()
			for i in 8:
				var corner: Vector3 = box.get_endpoint(i)
				corner.x *= side
				var p := _van.to_global(_posed_body(corner, _shell))
				if _camera.is_position_behind(p):
					return
				var screen := _camera.unproject_position(p)
				crop = Rect2(screen, Vector2.ONE) if crop == Rect2() else crop.expand(screen)
			if crop.size.x < 2.0 or crop.size.y < 1.0 or not Rect2(Vector2.ZERO, VIEW).grow(-15).encloses(crop):
				return
			masks.append(Rect2i(crop.grow(5)))
			union = crop if union == Rect2() else union.merge(crop)

	if _census:
		_groups[group] = true
		print("GSA_OTA_DELIVERY_HINGE_FRAME ", JSON.stringify([_tick, group, distance, speed, str(union)]))
		return
	_shell.mesh = _stock
	var a := _pixels()
	_shell.mesh = _live
	var b := _pixels()
	_shell.mesh = _stock
	var aa := _pixels()
	_shell.mesh = _live
	if a.is_empty() or a.size() != b.size() or a != aa:
		return
	var diff := _scan_hinges(a, b, masks)
	if diff.x >= 8 and diff.y == 0 and diff.z >= 10:
		if _out.is_empty():return
		var stride := a.size() / (VIEW.x * VIEW.y)
		var format := Image.FORMAT_RGBA8 if stride == 4 else Image.FORMAT_RGB8
		for pair in [["before",a],["after",b]]:
			if Image.create_from_data(VIEW.x,VIEW.y,false,format,pair[1]).save_png(_out.path_join("delivery-hinge-"+group+"-"+pair[0]+".png")) != OK:return
		_groups[group] = true
		print("GSA_OTA_DELIVERY_HINGE_RASTER ", JSON.stringify([_tick, group, distance, speed, diff.x, diff.y, diff.z]))


func _scan_hinges(a: PackedByteArray, b: PackedByteArray, masks: Array[Rect2i]) -> Vector3i:
	var result := Vector3i.ZERO
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var at := i * channels
		var delta := maxi(absi(a[at] - b[at]), maxi(absi(a[at + 1] - b[at + 1]), absi(a[at + 2] - b[at + 2])))
		if delta == 0:
			continue
		var pos := Vector2i(i % VIEW.x, i / VIEW.x)
		var inside := false
		for mask in masks:
			if mask.has_point(pos):
				inside = true
				break
		result.x += int(inside)
		result.y += int(not inside)
		if inside:
			result.z = maxi(result.z, delta)
	return result
