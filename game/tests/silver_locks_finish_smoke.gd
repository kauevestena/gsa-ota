extends "res://tests/street_cast_review.gd"
const Human=preload("res://street/street_human.gd")
const Face=preload("res://street/street_face.gd")
const Bank=preload("res://street/street_headwear_bank.gd")
const VIEW:=Vector2i(960,540)
const ROUTE:=[[KEY_D,50],[KEY_W,220],[0,2300]]
var _census:bool="--census-only" in OS.get_cmdline_user_args()
var _scope_only:bool="--geometry-only" in OS.get_cmdline_user_args()

func _run()->void:
	root.size=VIEW
	var packet:=Bank._read(Bank.PATH)
	if packet.size()!=5 or Bank.producer_fingerprint(Human,Face)!=Bank.PRODUCER:
		return _fail("Exact source-bound headwear bank required")
	var old_map:Image
	var new_map:Image
	for style in [1,2,3,4]:
		var old:=Human._paint_hair_map(style,true,true,true,false)
		var fresh:=Human._paint_hair_map(style)
		var matches:=0
		for row:Array in packet[3]:
			if row[0]==style:
				if row[1]!=64 or row[2]!=32 or row[3]!=true or row[4]!=Image.FORMAT_RGB8 or row[5]!=fresh.get_data():
					return _fail("Baked scalp maps diverged")
				matches+=1
		if matches!=1:return _fail("Missing style")
		if style!=1:
			if old.get_data()!=fresh.get_data():return _fail("Unrelated haircut changed")
			continue
		old_map=old;new_map=fresh
	var changed:=0
	var high:=0.0
	for y in 32:
		for x in 64:
			var a:=old_map.get_pixel(x,y)
			var b:=new_map.get_pixel(x,y)
			if a==b:continue
			changed+=1;high=maxf(high,absf(a.r-b.r))
			if b.r!=b.g or b.r!=b.b or y==31:return _fail("Crown tip or grayscale contract changed")
	print("SILVER_COUNT ",changed," max ",high)
	if changed!=1475 or high<.113 or high>.115:return _fail("Gathered crown contrast absent")
	var low:=1.0
	var light:=0.0
	for x in 64:
		var v:=new_map.get_pixel(x,10).r
		low=minf(low,v);light=maxf(light,v)
	if light-low<.075 or light-low>.38:return _fail("Street hair contrast outside existing budget")
	print("GSA_OTA_SILVER_LOCKS_SCOPE_PASS ",changed)
	if _scope_only:quit();return
	if not _census and DisplayServer.get_name()=="headless":return _fail("Native view required")
	change_scene_to_file("res://Title.tscn");await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():return _fail("Ordinary Street focus missing")
	_key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
	var walker:=current_scene.get_node("Walker") as CharacterBody3D
	var model:=current_scene.get_node("Pedestrians").get_child(0).get_node("StreetHuman") as Node3D
	var hair:=model._head_pivot.get_node("Headwear/HairShell") as MeshInstance3D
	var camera:=root.get_camera_3d()
	var live:=hair.material_override as StandardMaterial3D
	if model.face_id!=1 or live.albedo_texture.get_image().get_data()!=new_map.get_data():return _fail("Actual silver locks not using prepared texture")
	var old_material:=live.duplicate() as StandardMaterial3D
	old_material.albedo_texture=ImageTexture.create_from_image(old_map)
	var hits:Dictionary={}
	var tick:=0
	RenderingServer.render_loop_enabled=false
	for leg:Array in ROUTE:
		if leg[0]!=0:_key(leg[0],true)
		for i in int(leg[1]):
			await physics_frame
			tick+=1
			var feet:=model.to_global(Vector3(0,.04,0))
			var head:=model.to_global(Vector3(0,1.72,0))
			var depth:=-(camera.global_transform.affine_inverse()*feet).z
			var facing:float=(-hair.global_basis.z.normalized()).dot(hair.global_position.direction_to(camera.global_position))
			if depth<2.7 or depth>7.2 or facing<.40 or not walker.is_on_floor() or not _readable(walker,camera,feet,head,depth):continue
			if facing>=.75 and facing<.80:continue
			var mode:="front" if facing>=.80 else "oblique"
			if hits.has(mode):continue
			var rect:=Rect2()
			for z in 8:
				var point:=camera.unproject_position(hair.to_global(hair.mesh.get_aabb().get_endpoint(z)))
				rect=Rect2(point,Vector2.ONE) if rect==Rect2() else rect.expand(point)
			if rect.size.x<17 or rect.size.y<14 or not root.get_visible_rect().grow(-8).encloses(rect):continue
			if _census:
				print("GSA_OTA_SILVER_LOCKS_FRAMING ",JSON.stringify([tick,mode,depth,facing,str(rect)]))
				hits[mode]=true
				continue
			if compare(hair,live,old_material,Rect2i(rect.grow(3)),mode,tick):
				hits[mode]=true
			if hits.size()==2:break
		if leg[0]!=0:_key(leg[0],false)
		if hits.size()==2:break
	RenderingServer.render_loop_enabled=true
	if hits.size()!=2:return _fail("Need two ordinary views of the silver locks")
	var id:=current_scene.get_instance_id()
	_key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
	if current_scene.scene_file_path!="res://Title.tscn":return _fail("Ordinary title exit missing")
	if not _census:
		await RenderingServer.frame_post_draw
		var stop:=Time.get_ticks_msec()+300
		while Time.get_ticks_msec()<stop:await process_frame
	for i in 4:await process_frame
	if is_instance_id_valid(id):return _fail("Street did not retire")
	print("GSA_OTA_SILVER_LOCKS_NORMAL_EXIT_PASS")
	print("GSA_OTA_SILVER_LOCKS_FRAMING_PASS 2" if _census else "GSA_OTA_SILVER_LOCKS_NATIVE_PASS 2")
	quit.call_deferred()

func compare(hair:MeshInstance3D,live:Material,old:Material,crop:Rect2i,mode:String,tick:int)->bool:
	hair.material_override=old;var a:=pixels()
	hair.material_override=live;var b:=pixels()
	hair.material_override=old;var again:=pixels()
	hair.material_override=live
	if a.is_empty() or a.size()!=b.size() or a!=again:return false
	var channels:=a.size()/(VIEW.x*VIEW.y)
	var strong:=0
	var outside:=0
	for i in VIEW.x*VIEW.y:
		var offset:=i*channels
		var delta:=maxi(absi(a[offset]-b[offset]),maxi(absi(a[offset+1]-b[offset+1]),absi(a[offset+2]-b[offset+2])))
		if delta==0:continue
		if not crop.has_point(Vector2i(i%VIEW.x,i/VIEW.x)):outside+=1
		elif delta>=4:strong+=1
	if outside!=0 or strong<12:return false
	var folder:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if folder.is_empty():return false
	for pair in [["before",a],["after",b]]:
		var img:=Image.create_from_data(VIEW.x,VIEW.y,false,Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8,pair[1])
		if img.save_png(folder.path_join("silver-locks-"+mode+"-"+pair[0]+".png"))!=OK:return false
	print("GSA_OTA_SILVER_LOCKS_RGB ",JSON.stringify([tick,mode,strong,outside]))
	return true

func pixels()->PackedByteArray:
	RenderingServer.force_draw(true,0.0)
	var img:=root.get_texture().get_image()
	return img.get_data() if img!=null and img.get_size()==VIEW else PackedByteArray()
