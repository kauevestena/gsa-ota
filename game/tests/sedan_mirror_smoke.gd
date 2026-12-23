extends "res://tests/sedan_rear_seal_smoke.gd"
## Compare old flat sedan mirrors with the inset rubber and opaque reflective glass.
const FRAME_CENTER := Vector3(.888,.352,-.841)
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")

class StockShell extends "res://street/street_vehicle_builder.gd":
	var _style := Style.HATCHBACK
	func _surface_arrays(style: Style, paint: Color, styled_body := false) -> Array:
		_style = style
		return super._surface_arrays(style, paint, styled_body)
	func _compact_mirror_glass(shell: PackedVector3Array) -> void:
		if _style == Style.SEDAN:
			_quad(shell[0],shell[1],shell[2],shell[3],Color("#69716b"),Vector3.BACK)
		else:
			super._compact_mirror_glass(shell)


func _run() -> void:
	root.size=VIEW
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if bank.size()!=5:return _fail("Missing fleet bank")
	var stock: ArrayMesh
	var wanted: ArrayMesh
	var tested:=0
	for k in bank:
		var before:Array=StockShell.new()._surface_arrays(k[0],k[1],k[2])
		var after:Array=Art.new()._surface_arrays(k[0],k[1],k[2])
		if var_to_bytes(after)!=var_to_bytes(bank[k]):return _fail("Packed geometry differs")
		if k[0]!=Art.Style.SEDAN:
			if var_to_bytes(before)!=var_to_bytes(after):return _fail("Non-sedan changed")
			continue
		if not _mirror_scope(before,after):return _fail("Mirror changed another face, dimensions, or mapping")
		tested+=1
		if k[2]:
			var a:=Art._make_mesh_instance(before);stock=a.mesh;a.free()
			var b:=Art._make_mesh_instance(after);wanted=b.mesh;b.free()
	if tested!=2 or stock==null or wanted==null or stock.get_aabb()!=wanted.get_aabb() or stock.get_surface_count()!=wanted.get_surface_count():
		return _fail("Stock sedan dimensions or surface count changed")
	print("GSA_OTA_SEDAN_MIRROR_SCOPE_PASS 2 4 20")
	if _scope_only:quit(0);return
	if DisplayServer.get_name()=="headless" and not _census:return _fail("Rendered review required")
	var accepted:=await _capture_mirror(stock,wanted)
	RenderingServer.render_loop_enabled=true
	unload_current_scene()
	for i in 4:await process_frame
	if not _census:await RenderingServer.frame_post_draw
	if not accepted:return _fail("Need both sun and shade mirror witnesses")
	print("GSA_OTA_SEDAN_MIRROR_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_MIRROR_NATIVE_PASS 2")
	quit(0)


func _triangles(rows: Array) -> Dictionary:
	var result := {}
	var ids: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
	for i in range(0,ids.size(),3):
		var corners := []
		for j in range(i,i+3):
			var v := ids[j]
			corners.append([rows[Mesh.ARRAY_VERTEX][v],rows[Mesh.ARRAY_NORMAL][v],
				rows[Mesh.ARRAY_COLOR][v],rows[Mesh.ARRAY_TEX_UV][v],rows[Mesh.ARRAY_TEX_UV2][v]])
		var key := var_to_bytes(corners).hex_encode()
		result[key] = result.get(key,0) + 1
	return result


func _mirror_scope(old: Array, new: Array) -> bool:
	var before := _triangles(old)
	var after := _triangles(new)
	var removed := 0
	var inserted := 0
	for pair in [[before,after],[after,before]]:
		for key: String in pair[0]:
			var count: int = pair[0][key] - pair[1].get(key,0)
			if count <= 0:
				continue
			for row in bytes_to_var(key.hex_decode()):
				var p: Vector3 = row[0]
				var normal: Vector3 = row[1]
				var color: Color = row[2]
				if absf(p.x)<.823 or absf(p.x)>.951 or p.y<.298 or p.y>.406 or p.z<-.854 or p.z>-.832:
					return false
				if normal.z<=.85 or color.a!=1.0 or row[3]!=Art.Glass.SOLID_UV or row[4]!=Art.SHELL_TAG:
					return false
			if pair[0] == before:
				removed += count
			else:
				inserted += count
	return removed == 4 and inserted == 20


func _capture_mirror(stock: ArrayMesh, wanted: ArrayMesh) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return false
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var car := current_scene.get_node("TrafficEast") as CharacterBody3D
	var shell := car.get_node("TrafficSedan") as MeshInstance3D
	var actor := current_scene.get_node("Walker") as CharacterBody3D
	var camera := root.get_camera_3d()
	var live := shell.mesh as ArrayMesh
	if var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(wanted.surface_get_arrays(0)):
		return false
	var sun := Vector3.ZERO
	for lamp in current_scene.get_children():
		if lamp is DirectionalLight3D and lamp.shadow_enabled:
			sun = lamp.global_basis.z
			break
	if sun == Vector3.ZERO:
		return false
	RenderingServer.render_loop_enabled = false
	# Walk west then north through the ordinary street entry.
	_key(KEY_A, true)
	for step in 300:
		await physics_frame
	_key(KEY_A, false)
	_key(KEY_W, true)
	for step in 20:
		await physics_frame
	_key(KEY_W, false)
	var last := car.global_position
	var hit := {"sun": false, "shade": false}
	var considered := {"sun": 0, "shade": 0}
	for tick in 3200:
		await physics_frame
		var speed := last.distance_to(car.global_position) * 60.0
		last = car.global_position
		if speed < 0.25 or not actor.is_on_floor() or root.get_camera_3d() != camera:
			continue
		var side := signf(shell.to_local(camera.global_position).x)
		var outward := shell.global_basis * Vector3(side*.13,0,1).normalized()
		var point := shell.to_global(_posed_body(Vector3(side*FRAME_CENTER.x,FRAME_CENTER.y,FRAME_CENTER.z), shell))
		var dist := point.distance_to(camera.global_position)
		if dist<2.5 or dist>7.0 or point.direction_to(camera.global_position).dot(outward)<.45:
			continue
		if not _visible(point+outward*.02,camera.global_position,car,actor):
			continue
		var rect := _mirror_rect(side,shell,camera)
		var opposite := _mirror_rect(-side,shell,camera)
		if rect.size.x<5 or rect.size.y<5 or not Rect2(Vector2.ZERO,VIEW).grow(-20).encloses(rect):
			continue
		var facing_sun := outward.dot(sun)
		if facing_sun<=.16:
			continue
		var lit := _visible(point+Vector3.UP*.03,point+sun*45,car,actor)
		var group := "sun" if lit else "shade"
		if hit[group]:
			continue
		considered[group] += 1
		if _census:
			print("GSA_OTA_SEDAN_MIRROR_FRAME ", JSON.stringify([tick, group, dist, facing_sun, lit, str(rect)]))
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
				printerr("Stock comparison did not repeat in the same camera")
				return false
			var secondary := Rect2i(opposite.grow(4.0)) if opposite.has_area() else Rect2i()
			var diff := _mirror_pixels(a,b,Rect2i(rect.grow(4.0)),secondary)
			if diff.y != 0:
				printerr("Pixels changed outside the mirror crop")
				return false
			if diff.x >= 8 and diff.z >= 12:
				print("GSA_OTA_SEDAN_MIRROR_RGB ", JSON.stringify([tick, group, dist, facing_sun, lit, diff.x, diff.z]))
				var stride := a.size() / (VIEW.x * VIEW.y)
				var format := Image.FORMAT_RGB8 if stride == 3 else Image.FORMAT_RGBA8
				if _out.is_empty() or Image.create_from_data(VIEW.x, VIEW.y, false, format, a).save_png(_out.path_join("sedan-mirror-" + group + "-before.png")) != OK or Image.create_from_data(VIEW.x, VIEW.y, false, format, b).save_png(_out.path_join("sedan-mirror-" + group + "-after.png")) != OK:
					return false
				hit[group] = true
		if hit.sun and hit.shade:
			break
	print("GSA_OTA_SEDAN_MIRROR_CONSIDERED ", JSON.stringify(considered))
	return hit.sun and hit.shade



# Each projected rear glass has its own tight bounds, never a union spanning
# the car body. Only the primary visible mirror establishes the contrast gate.
func _mirror_rect(side: float,shell: MeshInstance3D,camera: Camera3D) -> Rect2:
	var rect := Rect2()
	for v: Vector3 in [Vector3(side*.824,.299,-.833),Vector3(side*.95,.317,-.849),
			Vector3(side*.95,.388,-.849),Vector3(side*.824,.405,-.833)]:
		var p := shell.to_global(_posed_body(v,shell))
		if camera.is_position_behind(p):
			return Rect2()
		var screen := camera.unproject_position(p)
		rect = Rect2(screen,Vector2.ONE) if rect == Rect2() else rect.expand(screen)
	return rect


func _mirror_pixels(a: PackedByteArray,b: PackedByteArray,primary: Rect2i,secondary: Rect2i) -> Vector3i:
	var channels := a.size() / (VIEW.x * VIEW.y)
	var result := Vector3i.ZERO
	for i in VIEW.x * VIEW.y:
		var at := i*channels
		var delta := maxi(absi(a[at]-b[at]),maxi(absi(a[at+1]-b[at+1]),absi(a[at+2]-b[at+2])))
		if delta==0:
			continue
		var p := Vector2i(i%VIEW.x,i/VIEW.x)
		if primary.has_point(p):
			result.x += 1
			result.z = maxi(result.z,delta)
		elif not secondary.has_point(p):
			result.y += 1
	return result
