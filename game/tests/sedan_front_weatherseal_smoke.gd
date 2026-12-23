extends "res://tests/sedan_rear_seal_smoke.gd"
## Compare original sedan windshield-frame pigment in ordinary moving gameplay.
const FRAME_CENTER := Vector3(0,.475,-.83)
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")

class StockShell extends "res://street/street_vehicle_builder.gd":
	func _sedan_front_glass_rim(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
			lower_a: Vector3, lower_b: Vector3, upper_a: Vector3, upper_b: Vector3,
			outward: Vector3, rim_paint: Color) -> void:
		_quad(a,b,lower_b,lower_a,TRIM,outward)
		_quad(a,lower_a,upper_a,d,rim_paint,outward)
		_quad(lower_b,b,c,upper_b,rim_paint,outward)
		_quad(upper_a,upper_b,c,d,rim_paint.lightened(.047),outward)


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
		if not _weatherseal_scope(before,after):return _fail("Seal changed geometry, another face, or mapping")
		tested+=1
		if k[2]:
			var a:=Art._make_mesh_instance(before);stock=a.mesh;a.free()
			var b:=Art._make_mesh_instance(after);wanted=b.mesh;b.free()
	if tested!=2 or stock==null or wanted==null or stock.get_aabb()!=wanted.get_aabb() or stock.get_surface_count()!=wanted.get_surface_count():
		return _fail("Stock sedan dimensions or surface count changed")
	print("GSA_OTA_SEDAN_FRONT_WEATHERSEAL_SCOPE_PASS 2 6 9")
	if _scope_only:quit(0);return
	if DisplayServer.get_name()=="headless" and not _census:return _fail("Rendered review required")
	var accepted:=await _capture_front_seal(stock,wanted)
	RenderingServer.render_loop_enabled=true
	unload_current_scene()
	for i in 4:await process_frame
	if not _census:await RenderingServer.frame_post_draw
	if not accepted:return _fail("Need both sun and shade windshield witnesses")
	print("GSA_OTA_SEDAN_FRONT_WEATHERSEAL_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_FRONT_WEATHERSEAL_NATIVE_PASS 2")
	quit(0)


func _weatherseal_scope(old:Array,new:Array)->bool:
	var oi:PackedInt32Array=old[Mesh.ARRAY_INDEX]
	var ni:PackedInt32Array=new[Mesh.ARRAY_INDEX]
	if oi.size()!=ni.size() or old[Mesh.ARRAY_VERTEX].size()!=new[Mesh.ARRAY_VERTEX].size():return false
	var changes:=0
	var changed_triangles:Dictionary={}
	for i in oi.size():
		var j:=oi[i];var l:=ni[i]
		for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
			if old[channel][j]!=new[channel][l]:return false
		var x:Color=old[Mesh.ARRAY_COLOR][j];var y:Color=new[Mesh.ARRAY_COLOR][l]
		if x==y:continue
		var v:Vector3=new[Mesh.ARRAY_VERTEX][l]
		var n:Vector3=new[Mesh.ARRAY_NORMAL][l]
		if v.y<=.30 or v.y>=.665 or absf(v.x)>=.764 or v.z < -1.08 or v.z > -.58 or n.z>=-.60:return false
		if new[Mesh.ARRAY_TEX_UV][l]!=Art.Glass.SOLID_UV or new[Mesh.ARRAY_TEX_UV2][l]!=Art.SHELL_TAG or x.a!=y.a:return false
		changed_triangles[i/3]=true
		changes+=1
	return changes==9 and changed_triangles.size()==6


func _capture_front_seal(stock: ArrayMesh, wanted: ArrayMesh) -> bool:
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
	# Walk east, then north, without moving the camera or staging traffic.
	_key(KEY_D, true)
	for step in 526:
		await physics_frame
	_key(KEY_D, false)
	_key(KEY_W, true)
	for step in 65:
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
		var outward := shell.global_basis * Vector3(0, .5, -.391).normalized()
		var point := shell.to_global(_posed_body(FRAME_CENTER, shell))
		var dist := point.distance_to(camera.global_position)
		if dist < 3.5 or dist > 9.0 or point.direction_to(camera.global_position).dot(outward) < 0.50:
			continue
		if not _visible(point + outward * 0.02, camera.global_position, car, actor):
			continue
		var rect := Rect2()
		for v: Vector3 in [Vector3(-.764,.274,-1.08),Vector3(.764,.274,-1.08),Vector3(-.61,.665,-.58),Vector3(.61,.665,-.58)]:
			var p := shell.to_global(_posed_body(v, shell))
			if camera.is_position_behind(p): return false
			var screen := camera.unproject_position(p)
			rect = Rect2(screen, Vector2.ONE) if rect == Rect2() else rect.expand(screen)
		if rect.size.x < 25.0 or rect.size.y < 9.0 or not Rect2(Vector2.ZERO, VIEW).grow(-20.0).encloses(rect):
			continue
		# Require the weather seal to face the sun in both samples. A low
		# cosine alone does not prove the shaded car entered a shadow.
		var facing_sun := outward.dot(sun)
		if facing_sun <= 0.16:
			continue
		var lit := _visible(point + outward * 0.02, point + sun * 45.0, car, actor)
		var group := "sun" if lit else "shade"
		if hit[group]:
			continue
		considered[group] += 1
		if _census:
			print("GSA_OTA_SEDAN_FRONT_WEATHERSEAL_FRAME ", JSON.stringify([tick, group, dist, facing_sun, lit, str(rect)]))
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
			var diff := _scan(a, b, Rect2i(rect.grow(5.0)))
			if diff.y != 0:
				printerr("Pixels changed outside the windshield crop")
				return false
			if diff.x >= 30 and diff.z >= 12:
				print("GSA_OTA_SEDAN_FRONT_WEATHERSEAL_RGB ", JSON.stringify([tick, group, dist, facing_sun, lit, diff.x, diff.z]))
				var stride := a.size() / (VIEW.x * VIEW.y)
				var format := Image.FORMAT_RGB8 if stride == 3 else Image.FORMAT_RGBA8
				if _out.is_empty() or Image.create_from_data(VIEW.x, VIEW.y, false, format, a).save_png(_out.path_join("sedan-front-seal-" + group + "-before.png")) != OK or Image.create_from_data(VIEW.x, VIEW.y, false, format, b).save_png(_out.path_join("sedan-front-seal-" + group + "-after.png")) != OK:
					return false
				hit[group] = true
		if hit.sun and hit.shade:
			break
	print("GSA_OTA_SEDAN_FRONT_WEATHERSEAL_CONSIDERED ", JSON.stringify(considered))
	return hit.sun and hit.shade

