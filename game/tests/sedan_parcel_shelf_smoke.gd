extends "res://tests/sedan_rear_seal_smoke.gd"
const GLASS_CENTER := Vector3(0.0, 0.475, 1.00675)
const PANE_CORNERS := [Vector3(-0.6158,0.32092,1.224),Vector3(0.6158,0.32092,1.224),
	Vector3(-0.515308,0.62981,0.7895),Vector3(0.515308,0.62981,0.7895)]


func _run() -> void:
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if bank.size() != 5:
		return _fail("Expected five baked fleet rows")
	for style in [Art.Style.SEDAN, Art.Style.HATCHBACK, Art.Style.WAGON, Art.Style.DELIVERY]:
		for decorated in [false,true]:
			var arrays := Art.new()._surface_arrays(style, Color("#667782"), decorated)
			var marked := PackedByteArray()
			for i in arrays[Mesh.ARRAY_VERTEX].size():
				var v: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
				var n: Vector3 = arrays[Mesh.ARRAY_NORMAL][i]
				var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
				var lower := absf(v.y-0.32092)<0.0001 and absf(v.z-1.224)<0.0001
				var upper := absf(v.y-0.62981)<0.0001 and absf(v.z-0.7895)<0.0001
				marked.append(int(n.z>0.55 and n.z<0.60 and uv.x>0.25 and uv.x<0.5 and uv.y<0.25 and (lower or upper)))
			var faces := 0
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i in range(0,indices.size(),3):
				var count := marked[indices[i]]+marked[indices[i+1]]+marked[indices[i+2]]
				if count != 0 and count != 3:
					return _fail("Rear shelf marker reached a partial triangle")
				faces += int(count==3)
			if faces != (2 if style==Art.Style.SEDAN else 0):
				return _fail("Rear shelf scope must be only sedan and taxi rear glass")
	for key in bank:
		if var_to_bytes(bank[key]) != var_to_bytes(Art.new()._surface_arrays(key[0],key[1],key[2])):
			return _fail("Baked geometry changed")
	print("GSA_OTA_SEDAN_SHELF_SCOPE_PASS 2 2")
	if _scope_only:quit();return
	if not _census and DisplayServer.get_name()=="headless":return _fail("Need native sedan shelf evidence")
	var hit:Dictionary={"sun":false,"shade":false}
	for route in [[[0,3200]],[[KEY_W,610],[0,3000]]]:
		if not await _capture_heater(route,hit):
			return _fail("Sedan shelf went outside the intended rendered surface")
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
	# Release test-owned bank references after both normal exits.
	bank.clear()
	for i in 8:
		await process_frame
	print("GSA_OTA_SEDAN_SHELF_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_SHELF_NATIVE_PASS 2")
	quit.call_deferred()

func _capture_heater(route:Array,hit:Dictionary)->bool:
	change_scene_to_file("res://Title.tscn");await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():return false
	_key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
	var car:CharacterBody3D=current_scene.get_node("TrafficEast")
	var shell:MeshInstance3D=car.get_node("TrafficSedan")
	var live := shell.material_override as ShaderMaterial
	if live == null:
		return false
	var source := live.shader.code
	var anchor := "if (!cargo_live_role && abs(cargo_original.w - 1.375) < 0.004) { // sedan parcel shelf"
	if source.count(anchor) != 1:
		return false
	var old_shader := Shader.new()
	old_shader.code = source.replace(anchor,"if (false) {")
	var stock := live.duplicate() as ShaderMaterial
	stock.shader = old_shader
	for parameter in ["albedo_atlas","front_cabin"]:
		stock.set_shader_parameter(parameter,live.get_shader_parameter(parameter))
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
			var point:=shell.to_global(_posed_body(GLASS_CENTER,shell))
			var depth:=-(camera.global_transform.affine_inverse()*point).z
			if depth<3.0 or depth>12.0 or outward.dot(point.direction_to(camera.global_position))<.35 or camera.is_position_behind(point):continue
			if outward.dot(sun)<=.16 or not _visible(point+outward*.02,camera.global_position,car,actor):continue
			var rect:=Rect2(camera.unproject_position(point),Vector2.ZERO)
			for local: Vector3 in PANE_CORNERS:
				var wp := shell.to_global(_posed_body(local,shell))
				if camera.is_position_behind(wp):return false
				rect = rect.expand(camera.unproject_position(wp))
			if rect.size.x<35.0 or rect.size.y<12.0 or not Rect2(Vector2.ZERO,VIEW).grow(-20).encloses(rect):continue
			var lit:=_visible(point+outward*.02,point+sun*45.0,car,actor)
			var label:="sun" if lit else "shade"
			if hit[label]:continue
			if not _census:
				shell.material_override=stock
				var a:=_pixels()
				shell.material_override=live
				var b:=_pixels()
				shell.material_override=stock
				var aa:=_pixels()
				shell.material_override=live
				if a.is_empty() or a.size()!=b.size() or a!=aa:return false
				var diff:=_scan(a,b,Rect2i(rect.grow(6)))
				if diff.y!=0:return false
				if diff.x<18 or diff.z<3:continue
				var folder:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
				if not folder.is_empty():
					var format:=Image.FORMAT_RGBA8 if a.size()==VIEW.x*VIEW.y*4 else Image.FORMAT_RGB8
					if Image.create_from_data(VIEW.x,VIEW.y,false,format,a).save_png(folder.path_join("sedan-shelf-"+label+"-before.png"))!=OK or Image.create_from_data(VIEW.x,VIEW.y,false,format,b).save_png(folder.path_join("sedan-shelf-"+label+"-after.png"))!=OK:return false
				print("GSA_OTA_SEDAN_SHELF_RASTER ",JSON.stringify([label,diff.x,diff.y,diff.z]))
			hit[label]=true
			print("GSA_OTA_SEDAN_SHELF_VIEW ",JSON.stringify([label,tick,depth,outward.dot(sun),str(rect)]))
			if hit.sun and hit.shade:break
		if leg[0]:_key(leg[0],false)
		if hit.sun and hit.shade:break
	return true
