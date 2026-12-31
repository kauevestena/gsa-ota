extends "res://tests/street_cast_review.gd"

const PanelVan = preload("res://street/street_depot_panelvan.gd")
const VIEW := Vector2i(960, 540)
class Stock extends "res://street/street_depot_panelvan.gd":
	func _cargo_roof_press(p: Vector3,q: Vector3) -> void:
		_quad(_side_point(p,-1),_side_point(q,-1),_side_point(q,1),_side_point(p,1),COACH_PAINT.lightened(0.135),Vector3.UP)
const VAN_NOTE := Vector3(0.0, 1.077, 0.645)
var _stock_mesh: ArrayMesh
var _new_mesh: ArrayMesh
var _shell: MeshInstance3D
var _census := "--framing-only" in OS.get_cmdline_user_args()
var _capture := OS.get_environment("GSA_OTA_STREET_CAPTURE")

func _run() -> void:
	root.size = VIEW
	if not _census and DisplayServer.get_name() == "headless":
		return _fail("Native parked van frames require a renderer")
	PanelVan._van_samples = []
	var before := Stock.new().make_van()
	_stock_mesh = (before.get_node("PanelVanBody") as MeshInstance3D).mesh
	var stock_shape := before.get_child(1) as CollisionShape3D
	var stock_shape_transform := stock_shape.transform
	var stock_shape_size := (stock_shape.shape as BoxShape3D).size
	var stock_atlas := ((before.get_node("PanelVanBody") as MeshInstance3D).material_override as StandardMaterial3D).albedo_texture
	before.free()
	PanelVan._van_samples = []
	for east: bool in [true, false]:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		if not current_scene.get_node("Center/Content/Street").has_focus():
			return _fail("The Street entry lost keyboard focus")
		_key(KEY_ENTER, true)
		await process_frame
		_key(KEY_ENTER, false)
		await scene_changed
		var walker: CharacterBody3D = current_scene.get_node("Walker")
		var van: StaticBody3D = current_scene.get_node("DepotPanelVan")
		_shell = van.get_node("PanelVanBody")
		_new_mesh = _shell.mesh
		var collider := van.get_child(1) as CollisionShape3D
		if collider.transform != stock_shape_transform or (collider.shape as BoxShape3D).size != stock_shape_size \
				or _shell.material_override.albedo_texture != stock_atlas or not _scope():
			return _fail("Van roof press escaped the original roof or changed collision or paint atlas")
		if not await _walk_past(walker, van, east):
			return _fail("Need an unmodified Depot camera view on both walking approaches")
		# Finish the existing step sample before dropping the Street audio bus.
		if not _census:
			var step_player := walker._footsteps as AudioStreamPlayer3D
			var deadline := Time.get_ticks_msec() + 800
			while step_player.playing and Time.get_ticks_msec() < deadline:
				OS.delay_msec(4)
				await process_frame
			if step_player.playing:
				return _fail("The last footstep did not finish before Street exit")
			var idle_until := Time.get_ticks_msec() + maxi(40, ceili(AudioServer.get_output_latency() * 2000.0))
			while Time.get_ticks_msec() < idle_until:
				OS.delay_msec(4)
				await process_frame
		unload_current_scene()
		for i in 4:
			await process_frame
		if not _census:
			await RenderingServer.frame_post_draw
	print("GSA_OTA_PARKED_VAN_ROOF_PRESS_FRAMING_PASS 2" if _census else "GSA_OTA_PARKED_VAN_ROOF_PRESS_NATIVE_PASS 2")
	quit.call_deferred(0)


func _roof_triangle(arrays: Array, i: int) -> bool:
	for j in 3:
		var k: int = arrays[Mesh.ARRAY_INDEX][i+j]
		var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][k]
		if p.z < -0.11001 or p.z > 1.40001 or p.y < 1.069 or absf(p.x) > 0.6571:
			return false
	return true


func _split(arrays: Array) -> Array:
	var roof: Array = []
	var other: Array = []
	for i in range(0, arrays[Mesh.ARRAY_INDEX].size(), 3):
		var row: Array = []
		for j in 3:
			var k: int = arrays[Mesh.ARRAY_INDEX][i+j]
			var item: Array = []
			for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				item.append(arrays[slot][k])
			row.append(item)
		(roof if _roof_triangle(arrays,i) else other).append(row)
	return [roof,other]


func _scope() -> bool:
	var a := _stock_mesh.surface_get_arrays(0)
	var b := _new_mesh.surface_get_arrays(0)
	if _stock_mesh.get_aabb() != _new_mesh.get_aabb():
		print("AABB ",_stock_mesh.get_aabb()," ",_new_mesh.get_aabb())
		return false
	var first := _split(a)
	var second := _split(b)
	if first[0].size() != 2 or second[0].size() != 54 or first[1] != second[1]:
		print("ROOF_SCOPE ", first[0].size(), " ", second[0].size(), " ", first[1].size(), " ", second[1].size())
		return false
	var pressed := 0
	var original_tone: Color = first[0][0][0][2]
	for tri in second[0]:
		for row in tri:
			var v: Vector3 = row[0]
			var t := inverse_lerp(-0.11,1.40,v.z)
			var w := lerpf(.657,.656,t)
			var y := lerpf(1.079,1.077,t)
			if absf(v.x)>w+0.00001 or v.y>y+0.00001 or v.y<y-0.00501:
				print("ROOF_VERTEX ",v," ",w," ",y);return false
			if absf(v.x)>=w-0.00001 or t<.00001 or t>.99999:
				if absf(v.y-y)>.00001 or row[2]!=original_tone:
					print("ROOF_EDGE ",v," ",y," ",row[2]," ",original_tone);return false
			if v.y<y-.0049: pressed+=1
	if pressed != 48: return false
	print("GSA_OTA_PARKED_VAN_ROOF_PRESS_SCOPE_PASS 2 54 ",pressed)
	return true


func _walk_past(walker: CharacterBody3D, van: StaticBody3D, east: bool) -> bool:
	var camera := root.get_camera_3d()
	var wanted := 21.0 if east else 14.45
	var side := -1.0 if wanted > van.global_position.x else 1.0
	var hit := van.to_global(Vector3(VAN_NOTE.x * side, VAN_NOTE.y, VAN_NOTE.z))
	var out := Vector3.UP
	var sun := Vector3.ZERO
	for node in current_scene.get_children():
		if node is DirectionalLight3D and node.shadow_enabled:
			sun = node.global_basis.z
			break
	RenderingServer.render_loop_enabled = false
	_key(KEY_D, true)
	for i in 560:
		await physics_frame
		if walker.global_position.x >= wanted:
			break
	_key(KEY_D, false)
	if absf(walker.global_position.x - wanted) > 0.4:
		return false
	_key(KEY_W, true)
	var witnessed := false
	for i in 530:
		await physics_frame
		if i % 6 == 0 and i >= 340:
			var depth := -(camera.global_transform.affine_inverse() * hit).z
			var angle := out.dot(hit.direction_to(camera.global_position))
			if depth < 3 or depth > 8.5 or angle < 0.07 or camera.is_position_behind(hit):
				continue
			var px := camera.unproject_position(hit)
			if not Rect2(Vector2.ZERO, Vector2(VIEW)).grow(-35).has_point(px):
				continue
			var query := PhysicsRayQueryParameters3D.create(hit + out * 0.06, camera.global_position)
			query.exclude = [walker.get_rid(), van.get_rid()]
			if not walker.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
				continue
			query.to = hit + sun * 40
			var light := out.dot(sun) > 0.16 and walker.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
			if _census:
				print("GSA_OTA_PARKED_VAN_ROOF_PRESS_VIEW ", JSON.stringify([i, side, light, depth, angle]))
				witnessed = true
				break
			var bounds := Rect2()
			for y: float in [1.069, 1.080]:
				for z: float in [-0.11, 1.40]:
					for x: float in [-0.657, 0.657]:
						var pos := van.to_global(Vector3(x, y, z))
						if camera.is_position_behind(pos):
							return false
						var pixel := camera.unproject_position(pos)
						bounds = Rect2(pixel, Vector2.ONE) if bounds == Rect2() else bounds.expand(pixel)
			if not Rect2(Vector2.ZERO, Vector2(VIEW)).grow(-12).encloses(bounds):
				continue
			_shell.mesh = _stock_mesh
			var a := _pixels()
			_shell.mesh = _new_mesh
			var b := _pixels()
			_shell.mesh = _stock_mesh
			var stable := _pixels()
			_shell.mesh = _new_mesh
			if a.is_empty() or a.size() != b.size() or a != stable:
				continue
			var d := _scan(a, b, Rect2i(bounds.grow(3)))
			if d.x >= 40 and d.y == 0 and d.z >= 6:
				var name := "parked-van-roof-press-east" if east else "parked-van-roof-press-west"
				if not _capture.is_empty() and not _save_frames(name, a, b):
					break
				print("GSA_OTA_PARKED_VAN_ROOF_PRESS_RASTER ", JSON.stringify([i, side, light, depth, angle, d.x, d.y, d.z]))
				witnessed = true
				break
	_key(KEY_W, false)
	RenderingServer.render_loop_enabled = true
	return witnessed


func _save_frames(name: String, first: PackedByteArray, second: PackedByteArray) -> bool:
	var format := Image.FORMAT_RGBA8 if first.size() == VIEW.x * VIEW.y * 4 else Image.FORMAT_RGB8
	return Image.create_from_data(VIEW.x, VIEW.y, false, format, first).save_png(
		_capture.path_join(name + "-before.png")) == OK \
		and Image.create_from_data(VIEW.x, VIEW.y, false, format, second).save_png(
		_capture.path_join(name + "-after.png")) == OK


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var image := root.get_texture().get_image()
	return image.get_data() if image != null and image.get_size() == VIEW else PackedByteArray()


func _scan(a: PackedByteArray, b: PackedByteArray, local: Rect2i) -> Vector3i:
	var result := Vector3i.ZERO
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var at := i * channels
		var delta := maxi(absi(a[at] - b[at]), maxi(absi(a[at+1] - b[at+1]), absi(a[at+2] - b[at+2])))
		if delta == 0:
			continue
		if local.has_point(Vector2i(i % VIEW.x, i / VIEW.x)):
			result.x += 1
			result.z = maxi(result.z, delta)
		else:
			result.y += 1
	return result
