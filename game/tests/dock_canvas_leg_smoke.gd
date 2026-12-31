extends "res://tests/track_arm_swing_smoke.gd"
const Footwear=preload("res://street/street_footwear.gd")
const ROUTE:=[[KEY_D,59],[KEY_W,241],[0,96],[KEY_A,143],[KEY_W,274],[0,1600]]
func surface(arrays: Array)->ArrayMesh:
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
func _run():
	root.size=VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	if current_scene==null or current_scene.scene_file_path=="res://Title.tscn":await scene_changed
	var walker:=current_scene.get_node("Walker") as CharacterBody3D
	var resident:=current_scene.get_node("Pedestrians").get_child(2) as Node3D
	var model:=resident.get_node("StreetHuman")
	if model.outfit_id!="dock worker":return _fail("Wrong resident")
	var legs:=model.find_children("TrouserCloth","MeshInstance3D",true,false)
	if legs.size()!=2:return _fail("Missing clothed legs")
	var a: Array=model._trouser_arrays(false,Footwear.CUTS[3].z,1.0,false)
	var b: Array=model._trouser_arrays(false,Footwear.CUTS[3].z,1.0,true)
	for channel in [Mesh.ARRAY_TEX_UV,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS,Mesh.ARRAY_INDEX]:
		if a[channel]!=b[channel]:return _fail("Skin or UV changed")
	var original_vertices: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var next_vertices: PackedVector3Array=b[Mesh.ARRAY_VERTEX]
	var moved:=0
	var peak:=0.0
	for i in original_vertices.size():
		var delta:=original_vertices[i].distance_to(next_vertices[i])
		if delta<=1e-7:continue
		moved+=1
		peak=maxf(peak,delta)
		if original_vertices[i].y<-.64 or original_vertices[i].y>-.25 or absf(original_vertices[i].y-next_vertices[i].y)>1e-7:
			return _fail("Leg vertices outside the cloth bands changed")
	if moved!=27 or peak<.014 or peak>.017:return _fail("Canvas relief did not match")
	print("GSA_OTA_DOCK_CANVAS_LEG_SCOPE_PASS 27")
	var stock_meshes: Array[ArrayMesh]=[surface(model._mirror_plain_trouser_samples(a)),surface(a)]
	var next_meshes: Array[ArrayMesh]=[surface(model._mirror_plain_trouser_samples(b)),surface(b)]
	var live_meshes: Array[Mesh]=[]
	for i in 2:
		var leg:=legs[i] as MeshInstance3D
		if leg.mesh.surface_get_arrays(0)!=next_meshes[i].surface_get_arrays(0):
			return _fail("Production canvas bind surface did not match")
		if leg.skin==null or leg.skeleton.is_empty():return _fail("Missing leg skin")
		live_meshes.append(leg.mesh)
	if not _framing and DisplayServer.get_name()=="headless":return _fail("Native renderer required")
	var camera:=root.get_camera_3d()
	var hits: Dictionary={}
	var sunlight:=Vector3.ZERO
	for n in current_scene.get_children():
		if n is DirectionalLight3D and n.shadow_enabled:sunlight=n.global_basis.z
	if sunlight.y<=.1:return _fail("Missing sun position")
	RenderingServer.render_loop_enabled=false
	var tick:=0
	for leg in ROUTE:
		if leg[0]!=0:_key(leg[0],true)
		for i in leg[1]:
			await physics_frame
			tick+=1
			if tick%3 or root.get_camera_3d()!=camera or not walker.is_on_floor():continue
			var feet:Vector3=model.to_global(Vector3.UP*0.04)
			var head:Vector3=model.to_global(Vector3.UP*1.72)
			var depth:=-(camera.global_transform.affine_inverse()*feet).z
			var rear:=resident.global_basis.z.dot(feet.direction_to(camera.global_position))
			if depth<3.4 or depth>8.6 or rear<0.49 or not _readable(walker,camera,feet,head,depth):continue
			var label:="rear" if rear>=.8 else "oblique"
			if hits.has(label):continue
			var crop:=Rect2()
			var shadow:=Rect2()
			for x:float in [-.31,.31]:
				for y:float in [.10,.92]:
					for z:float in [-.42,.42]:
						var v:Vector3=model.to_global(Vector3(x,y,z))
						var p:=camera.unproject_position(v)
						crop=Rect2(p,Vector2.ONE) if crop==Rect2() else crop.expand(p)
						var ground:float=model.global_position.y-.04
						var projected:Vector3=v-sunlight*((v.y-ground)/sunlight.y)
						var q:=camera.unproject_position(projected)
						shadow=Rect2(q,Vector2.ONE) if shadow==Rect2() else shadow.expand(q)
			if not root.get_visible_rect().grow(-14.0).encloses(crop):continue
			var witness:=[tick,depth,rear,crop.size.x,crop.size.y]
			if _framing or compare(legs,stock_meshes,live_meshes,Rect2i(crop.grow(5.0)),Rect2i(shadow.grow(9.0)),label,witness):
				hits[label]=witness
			if hits.size()==2:break
		if leg[0]!=0:_key(leg[0],false)
		if hits.size()==2:break
	RenderingServer.render_loop_enabled=true
	if hits.size()!=2:return _fail("Need two normal views")
	if not _framing and not await _finish_footstep_mix():return _fail("Final audio did not finish")
	print("GSA_OTA_DOCK_CANVAS_LEG_VIEW ",JSON.stringify(hits))
	# Release the harness-held render resources before returning to the
	# ordinary Title scene. Assert real scene retirement before quit.
	var street_id:=current_scene.get_instance_id()
	walker=null
	resident=null
	model=null
	camera=null
	legs.clear()
	a.clear()
	b.clear()
	stock_meshes.clear()
	next_meshes.clear()
	live_meshes.clear()
	original_vertices.clear()
	next_vertices.clear()
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(street_id) or current_scene.scene_file_path!="res://Title.tscn":
		return _fail("Dock canvas Street failed to retire")
	if not _framing:
		await RenderingServer.frame_post_draw
		await process_frame
	print("GSA_OTA_DOCK_CANVAS_LEG_FRAMING_PASS 2" if _framing else "GSA_OTA_DOCK_CANVAS_LEG_NATIVE_PASS 2")
	print("GSA_OTA_DOCK_CANVAS_LEG_NORMAL_EXIT_PASS")
	quit.call_deferred()
func snapshot()->Image:
	RenderingServer.force_draw(true,0.0)
	return root.get_texture().get_image()
func set_meshes(legs:Array,meshes:Array):
	for i in 2:legs[i].mesh=meshes[i]
func compare(legs:Array,stock:Array,live:Array,crop:Rect2i,shadow:Rect2i,label:String,witness:Array)->bool:
	set_meshes(legs,stock)
	var a:=snapshot()
	set_meshes(legs,live)
	var b:=snapshot()
	set_meshes(legs,stock)
	var repeat:=snapshot()
	set_meshes(legs,live)
	if a==null or b==null or repeat==null or a.get_data()!=repeat.get_data():return false
	var av:=a.get_data()
	var bv:=b.get_data()
	if av.is_empty() or av.size()!=bv.size():return false
	var channels:=av.size()/(VIEW.x*VIEW.y)
	var count:=0
	var outside:=0
	var peak:=0
	for i in VIEW.x*VIEW.y:
		var j:=i*channels
		var delta:=maxi(absi(av[j]-bv[j]),maxi(absi(av[j+1]-bv[j+1]),absi(av[j+2]-bv[j+2])))
		if delta==0:continue
		var p:=Vector2i(i%VIEW.x,i/VIEW.x)
		if not crop.has_point(p) and not shadow.has_point(p):outside+=1
		if crop.has_point(p) and delta>=4:
			count+=1
			peak=maxi(peak,delta)
	if outside!=0 or count<18 or peak<6:return false
	var d:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not d.is_empty():
		if a.save_png(d.path_join("dock-canvas-leg-"+label+"-before.png"))!=OK:return false
		if b.save_png(d.path_join("dock-canvas-leg-"+label+"-after.png"))!=OK:return false
	print("GSA_OTA_DOCK_CANVAS_LEG_RASTER ",JSON.stringify(witness+[label,count,outside,peak]))
	return true

