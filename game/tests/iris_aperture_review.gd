extends "res://tests/street_cast_review.gd"
## Same ordinary Street route, camera, character and tick. Compare the
## legacy dot and enlarged iris without moving the player or affecting gaze.
const Human = preload("res://street/street_human.gd")
const VIEW := Vector2i(960,540)
const ROUTE := [[KEY_D,445],[KEY_W,560],[KEY_A,80],[KEY_S,80],[0,1500]]
var census := "--census-only" in OS.get_cmdline_user_args()

func _run() -> void:
	root.size=VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	assert(current_scene.get_node("Center/Content/Street").has_focus())
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	await scene_changed
	var walker:=current_scene.get_node("Walker") as CharacterBody3D
	var resident:=current_scene.get_node("Pedestrians").get_child(3) as Node3D
	var actor:=resident.get_node("StreetHuman") as Human
	var cam:=root.get_camera_3d()
	var head:=actor._head_pivot
	var accepts: Dictionary={}
	var tick:=0
	RenderingServer.render_loop_enabled=false
	for leg: Array in ROUTE:
		var key: Key=leg[0]
		if key!=0:_key(key,true)
		for i in leg[1]:
			await physics_frame
			tick+=1
			var feet:=actor.to_global(Vector3(0,0.04,0))
			var top:=actor.to_global(Vector3(0,1.72,0))
			var depth:=-(cam.global_transform.affine_inverse()*feet).z
			var facing:=(-head.global_basis.z.normalized()).dot(head.global_position.direction_to(cam.global_position))
			if depth<2.0 or depth>5.2 or facing<0.40 or (facing>=0.75 and facing<0.80) or not walker.is_on_floor() or not _readable(walker,cam,feet,top,depth):
				continue
			var label: String="front" if facing>=0.80 else "oblique"
			if accepts.has(label) or not actor._irises[0].visible or not actor._irises[1].visible:
				continue
			var live:Array[ArrayMesh]=[]
			var old:Array[ArrayMesh]=[]
			var crop:=Rect2()
			var started:=false
			for eye in 2:
				var mark: MeshInstance3D=actor._irises[eye]
				var lid: MeshInstance3D=actor._eye_marks[eye*2]
				var side:= -1.0 if eye==0 else 1.0
				var at:=Vector2(side*0.036+float(actor._eye_step)*Human.IRIS_TRAVEL/Human.EYE_STEPS,actor._eye_line_y+0.00015)
				live.append(mark.mesh)
				var previous:=ArrayMesh.new()
				previous.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,actor._round_iris_sample_arrays(at,lid.mesh.get_faces(),false))
				old.append(previous)
				for mesh in [previous,mark.mesh]:
					for point: Vector3 in mesh.get_faces():
						var projected:=cam.unproject_position(mark.to_global(point))
						if not started:
							crop=Rect2(projected,Vector2.ZERO);started=true
						else:crop=crop.expand(projected)
			if not started or crop.size.x<4.0 or not root.get_visible_rect().grow(-8).encloses(crop.grow(3)):
				continue
			if census:
				print("IRIS_CENSUS ",label," ",depth," ",facing," ",crop)
				accepts[label]=true
			elif _compare(actor,old,live,Rect2i(crop.grow(4)),label):
				print("GSA_OTA_IRIS_GAMEPLAY_VIEW ",label," ",depth," ",facing," ",tick)
				accepts[label]=true
			if accepts.size()==2:break
		if key!=0:_key(key,false)
		if accepts.size()==2:break
	RenderingServer.render_loop_enabled=true
	if accepts.size()!=2:
		return _fail("Missing two ordinary iris comparison views: "+str(accepts))
	print("GSA_OTA_IRIS_GAMEPLAY_COMPARE_PASS 2")
	quit()

func _pixels()->PackedByteArray:
	RenderingServer.force_draw(true,0.0)
	var image:=root.get_texture().get_image()
	return image.get_data() if image!=null and image.get_size()==VIEW else PackedByteArray()

func _compare(actor:Human, old:Array[ArrayMesh], live:Array[ArrayMesh],crop:Rect2i,label:String)->bool:
	for i in 2:actor._irises[i].mesh=old[i]
	var a:=_pixels()
	for i in 2:actor._irises[i].mesh=live[i]
	var b:=_pixels()
	for i in 2:actor._irises[i].mesh=old[i]
	var aa:=_pixels()
	for i in 2:actor._irises[i].mesh=live[i]
	if a.is_empty() or a!=aa or a.size()!=b.size():return false
	var channels:=a.size()/(VIEW.x*VIEW.y)
	var strong:=0
	for i in VIEW.x*VIEW.y:
		var off:=i*channels
		var d:=maxi(absi(a[off]-b[off]),maxi(absi(a[off+1]-b[off+1]),absi(a[off+2]-b[off+2])))
		if d>0 and not crop.has_point(Vector2i(i%VIEW.x,i/VIEW.x)):return false
		if d>=4:strong+=1
	if strong<2:return false
	var format:=Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8
	for pair in [["before",a],["after",b]]:
		var image:=Image.create_from_data(VIEW.x,VIEW.y,false,format,pair[1])
		if image.save_png(_capture_dir.path_join("iris-aperture-"+label+"-"+pair[0]+".png"))!=OK:return false
	print("GSA_OTA_IRIS_RASTER ",label," ",strong," 0")
	return true
