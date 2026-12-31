extends "res://tests/street_cast_review.gd"
const Shoe = preload("res://street/street_footwear.gd")
const VIEW:=Vector2i(960,540)
const ROUTE:=[[KEY_D,584],[KEY_W,147],[0,3600]]
var _census:bool="--census-only" in OS.get_cmdline_user_args()
var _scope_only:bool="--geometry-only" in OS.get_cmdline_user_args()

func _run()->void:
	root.size=VIEW
	var bank:=Shoe._read_bank()
	if bank.size()!=12:return _fail("Expected all 12 stock footwear profiles")
	var before_meshes:Array[ArrayMesh]=[]
	var after_meshes:Array[ArrayMesh]=[]
	var changed_counts:Array[int]=[]
	for style in Shoe.CUTS.size():
		for side:float in [-1,1]:
			var before:=Shoe._build_arrays(style,side,Shoe.STREET_SOLE_HEIGHT,true,true,true,true,false)
			var after:=Shoe._build_arrays(style,side,Shoe.STREET_SOLE_HEIGHT)
			if bank[style*2+int(side==1)]!=after:return _fail("Baked footwear diverged")
			for field in Mesh.ARRAY_MAX:
				if (style!=5 or field!=Mesh.ARRAY_COLOR) and before[field]!=after[field]:
					return _fail("Unrelated footwear or geometry changed")
			if style!=5:continue
			var changed:=0
			for i in before[Mesh.ARRAY_COLOR].size():
				if before[Mesh.ARRAY_COLOR][i]==after[Mesh.ARRAY_COLOR][i]:continue
				var p:Vector3=before[Mesh.ARRAY_VERTEX][i]
				if p.y<-.02401 or p.y>.01301:return _fail("Street shoe sole or collar changed")
				changed+=1
			changed_counts.append(changed)
			var a:=ArrayMesh.new();a.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,before)
			var b:=ArrayMesh.new();b.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,after)
			if a.get_aabb()!=b.get_aabb():return _fail("Street shoe contact envelope changed")
			before_meshes.append(a);after_meshes.append(b)
	if changed_counts != [66,66]:
		return _fail("Two complete mirrored street shoe upper patterns required")
	print("GSA_OTA_QUILT_SHOE_FINISH_SCOPE_PASS ",changed_counts)
	if _scope_only:quit();return
	if DisplayServer.get_name()=="headless" and not _census:return _fail("Native renderer required")
	change_scene_to_file("res://Title.tscn");await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():return _fail("Normal title focus missing")
	_key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
	var walker:=current_scene.get_node("Walker") as CharacterBody3D
	var model:=current_scene.get_node("Pedestrians").get_child(4).get_node("StreetHuman") as Node3D
	var camera:=root.get_camera_3d()
	if model.outfit_id!="quilted vest" or model._shoes.size()!=2:return _fail("Quilted resident required")
	var shoes:Array= model._shoes
	var live:Array[ArrayMesh]=[]
	for i in 2:
		var m:=shoes[i].mesh as ArrayMesh
		if m.surface_get_arrays(0)!=after_meshes[i].surface_get_arrays(0):return _fail("Street shoe's live shoes must be the stock baked meshes")
		live.append(m)
	var hits:Dictionary={}
	var tick:=0
	RenderingServer.render_loop_enabled=false
	for leg:Array in ROUTE:
		if leg[0]!=0:_key(leg[0],true)
		for n in int(leg[1]):
			await physics_frame
			tick+=1
			var feet:Vector3=model.to_global(Vector3(0,.04,0))
			var head:Vector3=model.to_global(Vector3(0,1.72,0))
			var depth:=-(camera.global_transform.affine_inverse()*feet).z
			var incidence:float=(-model.global_basis.z.normalized()).dot(feet.direction_to(camera.global_position))
			if depth<2 or depth>7.2 or incidence<.40 or not walker.is_on_floor() or not _readable(walker,camera,feet,head,depth):continue
			if incidence>=.72 and incidence<.80:continue
			var mode:="front" if incidence>=.80 else "oblique"
			if hits.has(mode):continue
			var rects:Array[Rect2i]=[]
			var total:=0.0
			for i in 2:
				var rect:=shoe_rect(camera,shoes[i],live[i])
				if not root.get_visible_rect().grow(-10).encloses(rect):continue
				rects.append(Rect2i(rect.grow(3)))
				total+=rect.get_area()
			if rects.size()!=2 or total<230:continue
			if _census:
				print("GSA_OTA_QUILT_SHOE_FINISH_FRAMING ",JSON.stringify([tick,mode,depth,incidence,total]))
				hits[mode]=true
				if hits.size()==2:break
				continue
			for i in 2:shoes[i].mesh=before_meshes[i]
			var a:=pixels()
			for i in 2:shoes[i].mesh=live[i]
			var b:=pixels()
			for i in 2:shoes[i].mesh=before_meshes[i]
			var again:=pixels()
			for i in 2:shoes[i].mesh=live[i]
			if a.is_empty() or a!=again or a.size()!=b.size():return _fail("Street shoe shoe A/A render changed")
			var strong:=0
			var outside:=0
			var channels:=a.size()/(VIEW.x*VIEW.y)
			for j in VIEW.x*VIEW.y:
				var offset:=j*channels
				var delta:=maxi(absi(a[offset]-b[offset]),maxi(absi(a[offset+1]-b[offset+1]),absi(a[offset+2]-b[offset+2])))
				if delta==0:continue
				var p:=Vector2i(j%VIEW.x,j/VIEW.x)
				if not rects[0].has_point(p) and not rects[1].has_point(p):outside+=1
				elif delta>=4:strong+=1
			if outside!=0 or strong<18:continue
			var folder:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
			if folder.is_empty():return _fail("Evidence directory missing")
			for pair in [["before",a],["after",b]]:
				var image:=Image.create_from_data(VIEW.x,VIEW.y,false,Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8,pair[1])
				if image.save_png(folder.path_join("quilt-shoe-finish-"+mode+"-"+pair[0]+".png"))!=OK:return _fail("Could not save street shoe witness")
			print("GSA_OTA_QUILT_SHOE_FINISH_RGB ",JSON.stringify([tick,mode,depth,incidence,strong,outside]))
			hits[mode]=true
			if hits.size()==2:break
		if leg[0]!=0:_key(leg[0],false)
		if hits.size()==2:break
	RenderingServer.render_loop_enabled=true
	if hits.size()!=2:return _fail("Need front and oblique normal walking views")
	var street_id:=current_scene.get_instance_id()
	_key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
	if current_scene.scene_file_path!="res://Title.tscn":return _fail("Ordinary exit missing")
	if not _census:
		await RenderingServer.frame_post_draw
		var stop:=Time.get_ticks_msec()+300
		while Time.get_ticks_msec()<stop:await process_frame
	for i in 4:await process_frame
	if is_instance_id_valid(street_id):return _fail("Street did not retire")
	print("GSA_OTA_QUILT_SHOE_FINISH_NORMAL_EXIT_PASS")
	print("GSA_OTA_QUILT_SHOE_FINISH_FRAMING_PASS 2" if _census else "GSA_OTA_QUILT_SHOE_FINISH_NATIVE_PASS 2")
	quit.call_deferred()
func shoe_rect(camera:Camera3D,shoe:MeshInstance3D,mesh:ArrayMesh)->Rect2:
	var vertices:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var result:=Rect2(camera.unproject_position(shoe.to_global(vertices[0])),Vector2.ONE)
	for p in vertices:result=result.expand(camera.unproject_position(shoe.to_global(p)))
	return result
func pixels()->PackedByteArray:
	RenderingServer.force_draw(true,0.0)
	var img:=root.get_texture().get_image()
	return img.get_data() if img!=null and img.get_size()==VIEW else PackedByteArray()
