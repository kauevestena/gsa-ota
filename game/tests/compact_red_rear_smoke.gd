extends "res://tests/sedan_rear_seal_smoke.gd"
const LENS_CENTER:=Vector3(0,.071,1.830)
class StockShell extends "res://street/street_vehicle_builder.gd":
	func _compact_red_return(points: Array[Vector3], tone: Color, normal: Vector3, _side_return: bool) -> void:
		_quad(points[0],points[1],points[2],points[3],tone,normal)

func _run()->void:
	var bank:=Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	var stock:ArrayMesh
	var current:ArrayMesh
	for variant:bool in [false]:
		var paint:=Color("#815c50")
		var a:Array=StockShell.new()._surface_arrays(Art.Style.HATCHBACK,paint,variant)
		var b:Array=Art.new()._surface_arrays(Art.Style.HATCHBACK,paint,variant)
		var ai:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var bi:PackedInt32Array=b[Mesh.ARRAY_INDEX]
		if bi.size()!=ai.size() or not bank.has([Art.Style.HATCHBACK,paint,variant]) :
			return _fail("Compact red changed triangles or diverged from the authored bank")
		if "--old-bank" in OS.get_cmdline_user_args():
			if bank[[Art.Style.HATCHBACK,paint,variant]]!=a:return _fail("Stock generator differs from previous bank")
		elif bank[[Art.Style.HATCHBACK,paint,variant]]!=b:return _fail("New bank is not exact")
		var changed:=Vector2i.ZERO
		for i in ai.size():
			for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
				if a[attr][ai[i]]!=b[attr][bi[i]]:return _fail("Red tint displaced an old compact face or light tag")
			var prior:Color=a[Mesh.ARRAY_COLOR][ai[i]]
			var current_color:Color=b[Mesh.ARRAY_COLOR][bi[i]]
			if prior==current_color:continue
			var v:Vector3=b[Mesh.ARRAY_VERTEX][bi[i]]
			var tag:Vector2=b[Mesh.ARRAY_TEX_UV2][bi[i]]
			if prior!=Color("#a3463600") or prior.a!=0.0 or current_color.a!=0.0 or tag!=Vector2(1,0) \
					or absf(v.x)<.534 or absf(v.x)>.796 or v.y<.024 or v.y>.119 or v.z<1.705 or v.z>1.831:
				return _fail("Red tint reached outside the existing lower rear lenses")
			changed[int(v.x>0.0)]+=1
		if changed!=Vector2i(7,7):return _fail("Red corner scope differs "+str(changed))
		var x:=Art._make_mesh_instance(a);var y:=Art._make_mesh_instance(b)
		if x.mesh.get_aabb()!=y.mesh.get_aabb() or x.mesh.get_surface_count()!=y.mesh.get_surface_count():
			return _fail("Red changed fleet bounds or draw surfaces")
		stock=x.mesh;current=y.mesh
		x.free();y.free()
	for key in bank:
		if key[0]!=Art.Style.HATCHBACK and bank[key]!=StockShell.new()._surface_arrays(key[0],key[1],key[2]):
			return _fail("A different fleet variant changed")
	print("GSA_OTA_COMPACT_RED_REAR_SCOPE_PASS 7 7")
	if _scope_only or "--old-bank" in OS.get_cmdline_user_args():quit();return
	if not _census and DisplayServer.get_name()=="headless":return _fail("Need native compact rear red evidence")
	var hit:Dictionary={"sun":false,"shade":false}
	for route in [[[0,2200]]]:
		if not await _capture_red(route,stock,current,hit):
			return _fail("Compact rear red went outside the intended rendered surface")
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
		print("GSA_OTA_COMPACT_RED_REAR_NORMAL_EXIT_PASS")
	if not hit.sun or not hit.shade:return _fail("Need both true-sun and true-shade ordinary views")
	# Release test-owned mesh references after both normal exits.
	stock = null
	current = null
	bank.clear()
	for i in 8:
		await process_frame
	print("GSA_OTA_COMPACT_RED_REAR_FRAMING_PASS 2" if _census else "GSA_OTA_COMPACT_RED_REAR_NATIVE_PASS 2")
	quit.call_deferred()

func _capture_red(route:Array,stock:ArrayMesh,wanted:ArrayMesh,hit:Dictionary)->bool:
	change_scene_to_file("res://Title.tscn");await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():return false
	_key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
	var car:CharacterBody3D=current_scene.get_node("TrafficWest")
	var shell:MeshInstance3D=car.get_node("TrafficHatchback")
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
			var point:=shell.to_global(_posed_body(LENS_CENTER,shell))
			var depth:=-(camera.global_transform.affine_inverse()*point).z
			if depth<3.0 or depth>12.0 or outward.dot(point.direction_to(camera.global_position))<.35 or camera.is_position_behind(point):continue
			if outward.dot(sun)<=.16 or not _visible(point+outward*.02,camera.global_position,car,actor):continue
			var rects:Array[Rect2i]=[]
			var widths:=0.0
			var edge_y:=INF
			for flank:float in [-1.0,1.0]:
				var rect:=Rect2()
				for x:float in [.535,.795]:
					for y:float in [.025,.118]:
						for z:float in [1.706,1.830]:
							var wp:=shell.to_global(_posed_body(Vector3(flank*x,y,z),shell))
							var px:=camera.unproject_position(wp)
							rect=Rect2(px,Vector2.ONE) if rect==Rect2() else rect.expand(px)
				if not Rect2(Vector2.ZERO,VIEW).grow(-20).encloses(rect):break
				widths+=rect.size.x
				edge_y=minf(edge_y,rect.size.y)
				rects.append(Rect2i(rect.grow(4)))
			if rects.size()!=2 or widths<20.0 or edge_y<3.0:continue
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
				var diff:=_scan_red(a,b,rects)
				if diff.y!=0:return false
				if diff.x<10 or diff.z<7:continue
				var folder:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
				if not folder.is_empty():
					var format:=Image.FORMAT_RGBA8 if a.size()==VIEW.x*VIEW.y*4 else Image.FORMAT_RGB8
					if Image.create_from_data(VIEW.x,VIEW.y,false,format,a).save_png(folder.path_join("compact-red-rear-"+label+"-before.png"))!=OK or Image.create_from_data(VIEW.x,VIEW.y,false,format,b).save_png(folder.path_join("compact-red-rear-"+label+"-after.png"))!=OK:return false
				print("GSA_OTA_COMPACT_RED_REAR_RASTER ",JSON.stringify([label,diff.x,diff.y,diff.z]))
			hit[label]=true
			print("GSA_OTA_COMPACT_RED_REAR_VIEW ",JSON.stringify([label,tick,depth,outward.dot(sun),str(rects)]))
			if hit.sun and hit.shade:break
		if leg[0]:_key(leg[0],false)
		if hit.sun and hit.shade:break
	return true


func _scan_red(a:PackedByteArray,b:PackedByteArray,rects:Array[Rect2i])->Vector3i:
	var result:=Vector3i.ZERO
	var channels:=a.size()/(VIEW.x*VIEW.y)
	for i in VIEW.x*VIEW.y:
		var at:=i*channels
		var delta:=maxi(absi(a[at]-b[at]),maxi(absi(a[at+1]-b[at+1]),absi(a[at+2]-b[at+2])))
		if delta==0:continue
		var pixel:=Vector2i(i%VIEW.x,i/VIEW.x)
		var inside:=rects[0].has_point(pixel) or rects[1].has_point(pixel)
		result.x+=int(inside)
		result.y+=int(not inside)
		if inside:result.z=maxi(result.z,delta)
	return result
