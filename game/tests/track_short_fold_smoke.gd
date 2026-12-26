extends SceneTree
const Wardrobe = preload("res://street/street_wardrobe.gd")
const Painter = preload("res://street/street_wardrobe_painter.gd")
const VIEW := Vector2i(960,540)
var _census := DisplayServer.get_name()=="headless"
var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
const ROUTE := [[KEY_D,445],[KEY_W,520],[KEY_NONE,900],[KEY_A,82],[KEY_S,90],[KEY_NONE,1500],[KEY_D,440],[KEY_W,42],[KEY_NONE,3900]]
func _initialize():run.call_deferred()
func key(k:Key,v:bool):
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=v;Input.parse_input_event(e);Input.flush_buffered_events()
func posed(hand:MeshInstance3D,rig:Skeleton3D,arr:Array,i:int)->Vector3:
	var out:=Vector3.ZERO;var p:Vector3=arr[Mesh.ARRAY_VERTEX][i]
	for j in 4:
		var w:float=arr[Mesh.ARRAY_WEIGHTS][i*4+j]
		if w<=0.0:continue
		var bone:int=arr[Mesh.ARRAY_BONES][i*4+j]
		var bind:=hand.skin.get_bind_pose(bone)
		out+=w*(rig.get_bone_global_pose(bone)*bind*p)
	return rig.to_global(out)
func run() -> void:
	root.size=VIEW
	change_scene_to_file("res://Title.tscn");await scene_changed
	assert(current_scene.get_node("Center/Content/Street").has_focus())
	key(KEY_ENTER,true);await process_frame;key(KEY_ENTER,false);await scene_changed
	var walker:CharacterBody3D=current_scene.get_node("Walker")
	var resident:Node3D=current_scene.get_node("Pedestrians").get_child(3)
	var model:Node3D=resident.get_node("StreetHuman")
	assert(model.outfit_id=="track jacket")
	var hands:Array[MeshInstance3D]=[];var patches:Array[Array]=[];var arrays:Array[Array]=[]
	var live_meshes:Array[Mesh]=[];var stock_meshes:Array[Mesh]=[]
	var live_materials:Array[Material]=[];var stock_materials:Array[Material]=[]
	var tone:Color=model.trousers
	var texture:=Wardrobe.trouser_texture(tone,3,false,model.skin)
	var painted:=Painter._paint_trousers(tone,3,false,model.skin)
	var uncreased:=Painter._paint_trousers(tone,3,false,model.skin,true,true,false)
	var old_texture:=ImageTexture.create_from_image(uncreased)
	if texture.get_image().get_data()!=painted.get_data():
		return _fail("The baked short swatch differs from its painter")
	var changed:=0
	for y in 80:
		for x in 64:
			if painted.get_pixel(x,y)==uncreased.get_pixel(x,y):continue
			if x<5 or x>=59 or y<18 or y>=38 or x in [31,32]:
				return _fail("Short pigment escaped knee/shin panel")
			changed+=1
	if changed!=524:return _fail("Short cloth pigment census differs "+str(changed))
	for look in 5:
		var sample:=Color("#7d8580")
		var bare:=Color("#855942") if look==3 else Color.TRANSPARENT
		if look!=3 and Painter._paint_trousers(sample,look,false,bare).get_data()!=Painter._paint_trousers(sample,look,false,bare,true,true,false).get_data():
			return _fail("Another trouser style changed")
	if Painter._paint_trousers(Color("#343d3f"),3,false,Color.TRANSPARENT).get_data()!=Painter._paint_trousers(Color("#343d3f"),3,false,Color.TRANSPARENT,true,true,false).get_data():
		return _fail("Long track trousers changed")
	if Painter._paint_trousers(Color("#3a454c"),0,true,Color.TRANSPARENT).get_data()!=Painter._paint_trousers(Color("#3a454c"),0,true,Color.TRANSPARENT,true,true,false).get_data():
		return _fail("Survey cargo changed")
	for actor in current_scene.get_node("Pedestrians").get_children():
		var human:Node3D=actor.get_node("StreetHuman")
		for i in 2:
			var part:MeshInstance3D=human._trouser_rigs[i].get_parent().get_node("TrouserCloth")
			if human!=model and part.material_override.albedo_texture==texture:
				return _fail("A different resident received the shorts")
	for i in 2:
		var part:MeshInstance3D=model._trouser_rigs[i].get_parent().get_node("TrouserCloth")
		var arr:Array=part.mesh.surface_get_arrays(0);hands.append(part);arrays.append(arr)
		var live:=part.material_override as StandardMaterial3D
		if live.albedo_color!=Color.WHITE or live.albedo_texture!=texture:
			return _fail("Live track shorts lack baked cloth folds")
		live_meshes.append(part.mesh);stock_meshes.append(part.mesh);live_materials.append(live)
		var stock:=live.duplicate() as StandardMaterial3D
		stock.albedo_texture=old_texture;stock_materials.append(stock)
		var vertices:Array=[]
		for i_v in arr[Mesh.ARRAY_VERTEX].size():vertices.append(i_v)
		patches.append(vertices)
	print("GSA_OTA_TRACK_SHORT_SCOPE_PASS 2")
	print("TRACK_SHORT_CHANGED_TEXELS ",changed)
	var camera:=root.get_camera_3d()
	var tick:=0;var found:Dictionary={};var accepted:Dictionary={}
	RenderingServer.render_loop_enabled=false
	for leg in ROUTE:
		if leg[0]!=KEY_NONE:key(leg[0],true)
		for j in leg[1]:
			await physics_frame;tick+=1
			if not walker.is_on_floor():continue
			var feet:=model.to_global(Vector3.UP*.04);var head:=model.to_global(Vector3.UP*1.72)
			var depth:=-(camera.global_transform.affine_inverse()*feet).z
			if depth<3.0 or depth>7.8:continue
			if not root.get_visible_rect().grow(-12).has_point(camera.unproject_position(feet)) or not root.get_visible_rect().grow(-12).has_point(camera.unproject_position(head)):continue
			var sight:=PhysicsRayQueryParameters3D.create(camera.global_position,feet.lerp(head,.6));sight.exclude=[walker.get_rid()]
			if not walker.get_world_3d().direct_space_state.intersect_ray(sight).is_empty():continue
			var face:=(-resident.global_basis.z).dot(feet.direction_to(camera.global_position))
			var mode:="front" if face>=.76 else "oblique" if face>=.40 and face<.72 else ""
			if mode.is_empty():continue
			var boxes:Array[Rect2]=[]
			var score:=0.0
			for i in 2:
				var rig:Skeleton3D=model._trouser_rigs[i]
				var rect:=Rect2();var first:=true
				for v in patches[i]:
					var point:=posed(hands[i],rig,arrays[i],v)
					if camera.is_position_behind(point):continue
					var pix:=camera.unproject_position(point)
					rect=Rect2(pix,Vector2.ZERO) if first else rect.expand(pix);first=false
				if first or not root.get_visible_rect().grow(-12).encloses(rect):continue
				boxes.append(rect);score=maxf(score,rect.get_area())
			if boxes.size()!=2 or score<64.0:continue
			if not found.has(mode) or score>found[mode][0]:
				found[mode]=[score,tick,depth,face,str(boxes)]
				if not _census and not accepted.has(mode) and _compare(hands,stock_meshes,live_meshes,stock_materials,live_materials,boxes,mode,tick):
					accepted[mode]=true
			if not _census and accepted.size()==2:break
		if leg[0]!=KEY_NONE:key(leg[0],false)
		if not _census and accepted.size()==2:break
	RenderingServer.render_loop_enabled=true
	print("GSA_OTA_TRACK_SHORT_FRAMING ",JSON.stringify(found))
	if not _census and not await _finish_audio(walker):
		return _fail("Walking audio did not retire")
	var street_id:=current_scene.get_instance_id()
	key(KEY_ESCAPE,true);await scene_changed;key(KEY_ESCAPE,false)
	if current_scene==null or current_scene.scene_file_path!="res://Title.tscn":return _fail("Normal exit did not return to Title")
	if not _census:
		await RenderingServer.frame_post_draw
		var quiet:=Time.get_ticks_msec()+300
		while Time.get_ticks_msec()<quiet:await process_frame
	for i in 4:await process_frame
	if is_instance_id_valid(street_id):return _fail("Street remained alive after normal exit")
	print("GSA_OTA_TRACK_SHORT_NORMAL_EXIT_PASS")
	if (_census and found.size()!=2) or (not _census and accepted.size()!=2):
		return _fail("Need two normal walking views")
	print("GSA_OTA_TRACK_SHORT_FRAMING_PASS 2" if _census else "GSA_OTA_TRACK_SHORT_NATIVE_PASS 2")
	quit()

func _set_hands(hands:Array,meshes:Array,materials:Array)->void:
	for i in hands.size():
		hands[i].mesh=meshes[i]
		hands[i].material_override=materials[i]

func _pixels()->PackedByteArray:
	RenderingServer.force_draw(true,0.0)
	var image:=root.get_texture().get_image()
	return image.get_data() if image!=null and image.get_size()==VIEW else PackedByteArray()

func _compare(hands:Array,stock:Array,live:Array,old_mat:Array,new_mat:Array,rects:Array,mode:String,tick:int)->bool:
	_set_hands(hands,stock,old_mat);var a:=_pixels()
	_set_hands(hands,live,new_mat);var b:=_pixels()
	_set_hands(hands,stock,old_mat);var repeat:=_pixels()
	_set_hands(hands,live,new_mat)
	if a.is_empty() or a.size()!=b.size() or a!=repeat:return false
	var channels:=a.size()/(VIEW.x*VIEW.y)
	if channels!=3 and channels!=4:return false
	var masks:Array[Rect2i]=[]
	for r:Rect2 in rects:masks.append(Rect2i(r.grow(5)))
	var count:=0;var outside:=0;var peak:=0
	for i in VIEW.x*VIEW.y:
		var at:=i*channels
		var delta:=maxi(absi(a[at]-b[at]),maxi(absi(a[at+1]-b[at+1]),absi(a[at+2]-b[at+2])))
		var pos:=Vector2i(i%VIEW.x,i/VIEW.x)
		if delta>0 and not masks[0].has_point(pos) and not masks[1].has_point(pos):outside+=1
		if delta>=4:
			count+=1;peak=maxi(peak,delta)
	print("GSA_OTA_TRACK_SHORT_RASTER ",JSON.stringify([mode,tick,count,outside,peak]))
	if count<24 or outside!=0 or peak<6:return false
	if _output.is_empty():return true
	var fmt:=Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8
	for pair in [["before",a],["after",b]]:
		var img:=Image.create_from_data(VIEW.x,VIEW.y,false,fmt,pair[1])
		if img.save_png(_output.path_join("track-short-"+mode+"-"+pair[0]+".png"))!=OK:return false
	return true

func _finish_audio(walker:CharacterBody3D)->bool:
	var steps:=walker._footsteps as AudioStreamPlayer3D
	if steps!=null:
		var deadline:=Time.get_ticks_msec()+800
		while steps.playing and Time.get_ticks_msec()<deadline:
			OS.delay_msec(4);await process_frame
		if steps.playing:return false
	var grace:=maxi(60,ceili(AudioServer.get_output_latency()*2000.0))
	var deadline:=Time.get_ticks_msec()+grace
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(4);await process_frame
	return true

func _fail(reason:String)->void:
	push_error(reason);quit(1)
