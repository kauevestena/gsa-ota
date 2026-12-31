extends "res://tests/sedan_rear_seal_smoke.gd"
const LENS_CENTER:=Vector3(0,.28,1.67)
class StockShell extends "res://street/street_vehicle_builder.gd":
	func _init() -> void:
		sedan_deck_press = false

func _run()->void:
	var bank:=Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	var stock:ArrayMesh
	var current:ArrayMesh
	for variant:bool in [false,true]:
		var paint:=Color("#a58a4d") if variant else Color("#667782")
		var a:Array=StockShell.new()._surface_arrays(Art.Style.SEDAN,paint,variant)
		var b:Array=Art.new()._surface_arrays(Art.Style.SEDAN,paint,variant)
		var ai:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var bi:PackedInt32Array=b[Mesh.ARRAY_INDEX]
		if bi.size()!=ai.size() or not bank.has([Art.Style.SEDAN,paint,variant]) or bank[[Art.Style.SEDAN,paint,variant]]!=b:
			return _fail("Sedan deck changed face count or diverged from bank")
		var changed:=0
		var raised:=0
		for i in ai.size():
			var v:Vector3=a[Mesh.ARRAY_VERTEX][ai[i]]
			var w:Vector3=b[Mesh.ARRAY_VERTEX][bi[i]]
			var differs:=false
			for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
				if a[attr][ai[i]]!=b[attr][bi[i]]:differs=true
			if not differs:continue
			changed+=1
			if v.z<1.3399 or v.z>1.931 or v.y<.225 or v.y>.29 or absf(v.x-w.x)>.00001 or absf(v.z-w.z)>.00001 or w.y<v.y-.00001 or w.y>v.y+.0361:
				return _fail("Deck crown changed unrelated geometry")
			if w.y>v.y+.0001:
				if absf(v.x)>.00001:return _fail("Outer deck edge moved")
				raised+=1
		if changed<24 or raised<8:return _fail("Deck crown missing")
		var x:=Art._make_mesh_instance(a);var y:=Art._make_mesh_instance(b)
		if x.mesh.get_aabb()!=y.mesh.get_aabb() or x.mesh.get_surface_count()!=y.mesh.get_surface_count():
			return _fail("Trunk release changed fleet bounds or draw surfaces")
		if variant:stock=x.mesh;current=y.mesh
		x.free();y.free()
	for key in bank:
		if key[0]!=Art.Style.SEDAN and bank[key]!=StockShell.new()._surface_arrays(key[0],key[1],key[2]):
			return _fail("A different fleet variant changed")
	print("GSA_OTA_SEDAN_DECK_PRESS_SCOPE_PASS 2")
	if _scope_only:quit();return
	if not _census and DisplayServer.get_name()=="headless":return _fail("Need native sedan deck press evidence")
	var hit:Dictionary={"sun":false,"shade":false}
	for route in [[[0,3200]],[[KEY_W,610],[0,3000]]]:
		if not await _capture_trunk(route,stock,current,hit):
			return _fail("Sedan deck press went outside the intended rendered surface")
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
	print("GSA_OTA_SEDAN_DECK_PRESS_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_DECK_PRESS_NATIVE_PASS 2")
	print("GSA_OTA_SEDAN_DECK_PRESS_NORMAL_EXIT_PASS")
	quit.call_deferred()

func _capture_trunk(route:Array,stock:ArrayMesh,wanted:ArrayMesh,hit:Dictionary)->bool:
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
			var point:=shell.to_global(_posed_body(LENS_CENTER,shell))
			var depth:=-(camera.global_transform.affine_inverse()*point).z
			if depth<3.0 or depth>12.0 or outward.dot(point.direction_to(camera.global_position))<.35 or camera.is_position_behind(point):continue
			if not _visible(point+Vector3.UP*.04,camera.global_position,car,actor):continue
			var rect:=Rect2()
			for x:float in [-.88,.88]:
				for y:float in [.225,.32]:
					for z:float in [1.34,1.93]:
						var wp:=shell.to_global(_posed_body(Vector3(x,y,z),shell))
						var px:=camera.unproject_position(wp)
						rect=Rect2(px,Vector2.ONE) if rect==Rect2() else rect.expand(px)
			if not Rect2(Vector2.ZERO,VIEW).grow(-20).encloses(rect) or rect.size.x<7.5 or rect.size.y<1.4:continue
			var rects:Array[Rect2i]=[Rect2i(rect.grow(5)),Rect2i(rect.grow(5))]
			var lit:=sun.y>.16 and _visible(point+Vector3.UP*.05,point+sun*45.0,car,actor)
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
				var diff:=_scan_amber(a,b,rects)
				if diff.y!=0:return false
				if diff.x<15 or diff.z<8:continue
				var folder:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
				if not folder.is_empty():
					var format:=Image.FORMAT_RGBA8 if a.size()==VIEW.x*VIEW.y*4 else Image.FORMAT_RGB8
					if Image.create_from_data(VIEW.x,VIEW.y,false,format,a).save_png(folder.path_join("sedan-deck-press-"+label+"-before.png"))!=OK or Image.create_from_data(VIEW.x,VIEW.y,false,format,b).save_png(folder.path_join("sedan-deck-press-"+label+"-after.png"))!=OK:return false
				print("GSA_OTA_SEDAN_DECK_PRESS_RASTER ",JSON.stringify([label,diff.x,diff.y,diff.z]))
			hit[label]=true
			print("GSA_OTA_SEDAN_DECK_PRESS_VIEW ",JSON.stringify([label,tick,depth,outward.dot(sun),str(rects)]))
			if hit.sun and hit.shade:break
		if leg[0]:_key(leg[0],false)
		if hit.sun and hit.shade:break
	return true


func _scan_amber(a:PackedByteArray,b:PackedByteArray,rects:Array[Rect2i])->Vector3i:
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
