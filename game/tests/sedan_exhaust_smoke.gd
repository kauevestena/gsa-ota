extends "res://tests/sedan_rear_seal_smoke.gd"
const MOUTH:=Vector3(-0.555,-0.216,1.925)
class StockShell extends "res://street/street_vehicle_builder.gd":
	func _sedan_exhaust()->void:
		pass

func _run()->void:
	var bank:=Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	var stock:ArrayMesh
	var current:ArrayMesh
	var insertion:=0
	for variant:bool in [false,true]:
		var paint:=Color("#a58a4d") if variant else Color("#667782")
		var a:Array=StockShell.new()._surface_arrays(Art.Style.SEDAN,paint,variant)
		var b:Array=Art.new()._surface_arrays(Art.Style.SEDAN,paint,variant)
		var ai:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var bi:PackedInt32Array=b[Mesh.ARRAY_INDEX]
		if not variant:insertion=ai.size()-36 # before the existing grille louvers
		if bi.size()!=ai.size()+90 or not bank.has([Art.Style.SEDAN,paint,variant]) or bank[[Art.Style.SEDAN,paint,variant]]!=b:
			return _fail("Expected 30 new outlet triangles and an exact authored fleet row")
		for i in ai.size():
			var j:=i if i<insertion else i+90
			for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
				if a[attr][ai[i]]!=b[attr][bi[j]]:return _fail("The outlet displaced an old sedan face")
		for i in range(insertion,insertion+90):
			var v:Vector3=b[Mesh.ARRAY_VERTEX][bi[i]]
			if v.x < -.619 or v.x > -.491 or v.y < -.258 or v.y > -.174 or v.z < 1.812 or v.z > 1.926:
				return _fail("The outlet escaped the original body envelope")
		var x:=Art._make_mesh_instance(a);var y:=Art._make_mesh_instance(b)
		if x.mesh.get_aabb()!=y.mesh.get_aabb() or x.mesh.get_surface_count()!=y.mesh.get_surface_count():
			return _fail("The outlet changed fleet bounds or draw surfaces")
		if variant:stock=x.mesh;current=y.mesh
		x.free();y.free()
	for key in bank:
		if key[0]!=Art.Style.SEDAN and bank[key]!=StockShell.new()._surface_arrays(key[0],key[1],key[2]):
			return _fail("A different fleet variant changed")
	print("GSA_OTA_SEDAN_EXHAUST_SCOPE_PASS 30 30")
	if _scope_only:quit();return
	if not _census and DisplayServer.get_name()=="headless":return _fail("Need native sedan outlet evidence")
	var hit:Dictionary={"sun":false,"shade":false}
	for route in [[[0,3200]],[[KEY_W,610],[0,3000]]]:
		if not await _capture_outlet(route,stock,current,hit):
			return _fail("Sedan exhaust went outside the intended rendered surface")
		# Exit via the same user-visible Street -> Title transition as the
		# existing delivery-lens test, and let audio playback retire in real
		# time. Fast fixed-FPS frames alone do not drain native audio refs.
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
		if is_instance_id_valid(street_id):
			return _fail("Street remained alive after normal exit")
	if not hit.sun or not hit.shade:return _fail("Need both true-sun and true-shade ordinary views")
	# Release test-owned mesh references after both normal exits.
	stock = null
	current = null
	bank.clear()
	for i in 8:
		await process_frame
	print("GSA_OTA_SEDAN_EXHAUST_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_EXHAUST_NATIVE_PASS 2")
	quit.call_deferred()

func _capture_outlet(route:Array,stock:ArrayMesh,wanted:ArrayMesh,hit:Dictionary)->bool:
	change_scene_to_file("res://Title.tscn");await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():return false
	_key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
	var car:CharacterBody3D=current_scene.get_node("TrafficEast")
	var shell:MeshInstance3D=car.get_node("TrafficSedan")
	var live:ArrayMesh=shell.mesh
	if live.surface_get_arrays(0)!=wanted.surface_get_arrays(0):return false
	var actor:CharacterBody3D=current_scene.get_node("Walker")
	var camera:=root.get_camera_3d()
	var sun:=Vector3.ZERO
	for lamp in current_scene.get_children():
		if lamp is DirectionalLight3D and lamp.shadow_enabled:sun=lamp.global_basis.z;break
	if sun==Vector3.ZERO:return false
	RenderingServer.render_loop_enabled=false
	var prev:=car.global_position
	var tick:=0
	for leg in route:
		if leg[0]:_key(leg[0],true)
		for i in leg[1]:
			await physics_frame;tick+=1
			var speed:=prev.distance_to(car.global_position)*60.0;prev=car.global_position
			if i%2!=0 or speed<.25 or not actor.is_on_floor() or root.get_camera_3d()!=camera:continue
			var outward:=car.global_basis.z
			var point:=shell.to_global(_posed_body(MOUTH,shell))
			var depth:=-(camera.global_transform.affine_inverse()*point).z
			if depth<3.0 or depth>12.0 or outward.dot(point.direction_to(camera.global_position))<.35 or camera.is_position_behind(point):continue
			if outward.dot(sun)<=.16 or not _visible(point+outward*.02,camera.global_position,car,actor):continue
			var rect:=Rect2(camera.unproject_position(point),Vector2.ZERO)
			for x:float in [-.064,.064]:
				for y:float in [-.042,.042]:
					for z:float in [-.112,.002]:
						var wp:=shell.to_global(_posed_body(MOUTH+Vector3(x,y,z),shell))
						rect=rect.expand(camera.unproject_position(wp))
			if rect.size.x<8.0 or rect.size.y<4.0 or not Rect2(Vector2.ZERO,VIEW).grow(-20).encloses(rect):continue
			var lit:=_visible(point+outward*.02,point+sun*45.0,car,actor)
			var label:="sun" if lit else "shade"
			if hit[label]:continue
			if not _census:
				shell.mesh=stock
				var a:=_pixels()
				shell.mesh=live
				var b:=_pixels()
				shell.mesh=stock
				var aa:=_pixels()
				shell.mesh=live
				if a.is_empty() or a.size()!=b.size() or a!=aa:return false
				var diff:=_scan(a,b,Rect2i(rect.grow(6)))
				if diff.y!=0:return false
				if diff.x<12 or diff.z<16:continue
				var folder:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
				if not folder.is_empty():
					var format:=Image.FORMAT_RGBA8 if a.size()==VIEW.x*VIEW.y*4 else Image.FORMAT_RGB8
					if Image.create_from_data(VIEW.x,VIEW.y,false,format,a).save_png(folder.path_join("sedan-exhaust-"+label+"-before.png"))!=OK or Image.create_from_data(VIEW.x,VIEW.y,false,format,b).save_png(folder.path_join("sedan-exhaust-"+label+"-after.png"))!=OK:return false
				print("GSA_OTA_SEDAN_EXHAUST_RASTER ",JSON.stringify([label,diff.x,diff.y,diff.z]))
			hit[label]=true
			print("GSA_OTA_SEDAN_EXHAUST_VIEW ",JSON.stringify([label,tick,depth,outward.dot(sun),str(rect)]))
			if hit.sun and hit.shade:break
		if leg[0]:_key(leg[0],false)
		if hit.sun and hit.shade:break
	return true
