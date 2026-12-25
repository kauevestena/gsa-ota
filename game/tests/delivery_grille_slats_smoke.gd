extends "res://tests/sedan_rear_seal_smoke.gd"
## Six grille-only triangles inside the original delivery carrier.
const LENS_CENTER := Vector3(0.0,0.061,-1.877)
const Builder = preload("res://street/street_vehicle_builder.gd")

func _run() -> void:
	var bank:=Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	var stock:ArrayMesh
	var wanted:ArrayMesh
	for key in bank:
		var legacy:=Builder.new()
		legacy.delivery_grille_slats=false
		var before:Array=legacy._surface_arrays(key[0],key[1],key[2])
		var after:Array=Art.new()._surface_arrays(key[0],key[1],key[2])
		if bank[key]!=after:return _fail("Exact authored and baked rows must agree")
		if key[0]!=Art.Style.DELIVERY:
			if before!=after:return _fail("Unrelated fleet body changed")
			continue
		var a:PackedInt32Array=before[Mesh.ARRAY_INDEX]
		var b:PackedInt32Array=after[Mesh.ARRAY_INDEX]
		if b.size()!=a.size()+18:return _fail("Exactly six new grille triangles")
		for i in a.size():
			for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
				if before[attr][a[i]]!=after[attr][b[i]]:
					return _fail("Prior authored corner changed")
		var counts:={}
		for i in range(a.size(),b.size()):
			var v:Vector3=after[Mesh.ARRAY_VERTEX][b[i]]
			var color:Color=after[Mesh.ARRAY_COLOR][b[i]]
			if absf(absf(v.x))>.305 or v.y<.02799 or v.y>.09401 or not after[Mesh.ARRAY_NORMAL][b[i]].is_equal_approx(Vector3(0,-.011/.104,-1).normalized()):
				return _fail("A grille strip escaped its original envelope: "+str(v)+" normal "+str(after[Mesh.ARRAY_NORMAL][b[i]]))
			var found:=false
			for band in 3:
				var mid:=.034+band*.027
				for sign_y:float in [-1.,1.]:
					var y:=mid+sign_y*.006
					var x:=.272+band*.012+(.004 if sign_y>0. else 0.)
					var z:float=-1.866-.006-.011*(y-.013)/.104
					if absf(v.y-y)<.00001 and absf(absf(v.x)-x)<.00001 and absf(v.z-z)<.00001 \
						and color==(Color("#87918a") if sign_y>0. else Color("#28312d")):
						counts[band]=int(counts.get(band,0))+1
						found=true
			if not found:return _fail("Grille geometry or pigment differs")
		if counts.size()!=3 or counts.values().any(func(n):return n!=6):return _fail("Every slat must contain two exact triangles")
		var x:=Art._make_mesh_instance(before);var y:=Art._make_mesh_instance(after)
		if x.mesh.get_aabb()!=y.mesh.get_aabb() or y.mesh.get_surface_count()!=1:return _fail("Old envelope and surface budget")
		stock=x.mesh;wanted=y.mesh;x.free();y.free()
	if stock==null or wanted==null:return _fail("Missing delivery row")
	print("GSA_OTA_DELIVERY_GRILLE_SLATS_SCOPE_PASS 6")
	if _scope_only:
		quit();return
	if DisplayServer.get_name()=="headless" and not _census:
		return _fail("Optical fluting needs native rendered evidence")
	var accepted:=await _capture_glass(stock,wanted)
	var street_id:=current_scene.get_instance_id()
	RenderingServer.render_loop_enabled=true
	_key(KEY_ESCAPE,true)
	await scene_changed
	_key(KEY_ESCAPE,false)
	if current_scene==null or current_scene.scene_file_path!="res://Title.tscn":
		return _fail("Normal exit did not return to Title")
	if not _census:
		await RenderingServer.frame_post_draw
		var quiet_until:=Time.get_ticks_msec()+300
		while Time.get_ticks_msec()<quiet_until:
			await process_frame
	for i in 4:await process_frame
	if is_instance_id_valid(street_id):return _fail("Street still alive after normal exit")
	stock=null;wanted=null;bank.clear()
	for i in 8:await process_frame
	if not accepted:return _fail("Need ordinary sun and shade grille witnesses")
	print("GSA_OTA_DELIVERY_GRILLE_SLATS_FRAMING_PASS 2" if _census else "GSA_OTA_DELIVERY_GRILLE_SLATS_NATIVE_PASS 2")
	quit()


func _capture_glass(stock: ArrayMesh, wanted: ArrayMesh) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return false
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var car := current_scene.get_node("TrafficDockVan") as CharacterBody3D
	var shell := car.get_node("TrafficDelivery") as MeshInstance3D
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
		var outward := -car.global_basis.z
		var point := shell.to_global(_posed_body(LENS_CENTER, shell))
		var dist := point.distance_to(camera.global_position)
		if dist < 4.5 or dist > 8.0 or point.direction_to(camera.global_position).dot(outward) < 0.38:
			continue
		if not _visible(point + outward * 0.02, camera.global_position, car, actor):
			continue
		var rect := Rect2()
		for x: float in [-0.305, 0.305]:
			for y: float in [-0.041, 0.041]:
				for z: float in [-0.002, 0.002]:
					var p := shell.to_global(_posed_body(LENS_CENTER + Vector3(x, y, z), shell))
					if camera.is_position_behind(p):
						return false
					var screen := camera.unproject_position(p)
					rect = Rect2(screen, Vector2.ONE) if rect == Rect2() else rect.expand(screen)
		if rect.size.x < 25.0 or rect.size.y < 6.0 or not Rect2(Vector2.ZERO, VIEW).grow(-21.0).encloses(rect):
			continue
		# Require the grille to face the sun in both samples. A low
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
			print("GSA_OTA_DELIVERY_GRILLE_SLATS_FRAME ", JSON.stringify([tick, group, dist, facing_sun, lit, str(rect)]))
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
			var diff := _scan(a, b, Rect2i(rect.grow(6.0)))
			if diff.y != 0:
				printerr("Pixels changed outside the grille crop")
				return false
			if diff.x >= 8 and diff.z >= 8:
				print("GSA_OTA_DELIVERY_GRILLE_SLATS_RGB ", JSON.stringify([tick, group, dist, facing_sun, lit, diff.x, diff.z]))
				hit[group] = true
				var output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
				if not output.is_empty():
					var format := Image.FORMAT_RGBA8 if a.size()==VIEW.x*VIEW.y*4 else Image.FORMAT_RGB8
					for pair in [["before",a],["after",b]]:
						var image:=Image.create_from_data(VIEW.x,VIEW.y,false,format,pair[1])
						assert(image.save_png(output.path_join("delivery-grille-slats-"+group+"-"+pair[0]+".png"))==OK)
		if hit.sun and hit.shade:
			break
	print("GSA_OTA_DELIVERY_GRILLE_SLATS_CONSIDERED ", JSON.stringify(considered))
	return hit.sun and hit.shade
