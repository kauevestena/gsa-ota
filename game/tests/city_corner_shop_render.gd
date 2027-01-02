extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
var _output:=OS.get_environment("GSA_OTA_SCALE_CAPTURE")
func _initialize()->void:
	_run.call_deferred()
func fail(msg:String)->void:
	push_error(msg);quit(1)
func snapshot(camera:Camera3D,name:String,point:Vector3,target:Vector3,up:Vector3=Vector3.UP)->bool:
	camera.global_position=point;camera.look_at(target,up);camera.make_current()
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.force_draw(true,0.0)
	var image:=root.get_texture().get_image()
	return image!=null and image.get_width()>=960 and image.save_png(_output.path_join(name+".png"))==OK
func key(k:Key,on:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=k;e.physical_keycode=k;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()

func avatar_bounds(avatar:Node3D)->AABB:
	var low:=Vector3(INF,INF,INF)
	var high:=-low
	for inst in avatar.find_children("*","MeshInstance3D",true,false):
		if not inst.visible or inst.mesh==null:continue
		var b:AABB=inst.mesh.get_aabb()
		for corner in 8:
			var p:Vector3=inst.global_transform*(b.position+Vector3(b.size.x if corner&1 else 0,b.size.y if corner&2 else 0,b.size.z if corner&4 else 0))
			low=low.min(p);high=high.max(p)
	return AABB(low,high-low)
func _run()->void:
	if _output.is_empty() or DisplayServer.get_name()=="headless":
		fail("Requires actual native rendering and a capture folder");return
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	for i in 45:await physics_frame
	var city:=current_scene
	var player:=city.get_node("Walker") as CharacterBody3D
	var car:=city.get_node("SurveyCar") as CharacterBody3D
	var camera:=city.get_node("Camera") as Camera3D
	var bounds:=avatar_bounds(player._avatar)
	var collider_shape:CollisionShape3D
	for child in car.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D: collider_shape=child;break
	if collider_shape==null or not bounds.size.is_finite():
		fail("Could not measure actual avatar and car");return
	var width:=0.0
	for row in city._roads:
		if row.id=="east_e_120":
			width=row.bounds[2]-row.bounds[0];break
	if width!=13.5:
		fail("Unexpected source avenue width");return
	# Real paused source scene, ordinary default camera on the first image.
	RenderingServer.force_draw(true,0.0)
	var ordinary:=root.get_texture().get_image()
	if ordinary==null or ordinary.save_png(_output.path_join("gameplay.png"))!=OK:
		fail("Missing normal gameplay render");return
	paused=true
	root.use_occlusion_culling=false
	var review:=camera
	review.fov=52;review.near=.08;review.far=530
	if not await snapshot(review,"human-and-car",Vector3(129.5,2.8,-117.5),Vector3(123.35,1.05,-125.7)):
		fail("Missing closer diagnostic render");return
	review.fov=70
	if not await snapshot(review,"street-eye-level",Vector3(130.5,1.68,-116.5),Vector3(123.5,1.35,-155.0)):
		fail("Missing eye-level render");return
	review.projection=Camera3D.PROJECTION_ORTHOGONAL
	review.size=25.0
	if not await snapshot(review,"overhead",Vector3(120,36,-126),Vector3(120,0,-126),Vector3.FORWARD):
		fail("Missing measured overhead render");return
	var west:=review.unproject_position(Vector3(113.25,0,-126))
	var east:=review.unproject_position(Vector3(126.75,0,-126))
	review.projection=Camera3D.PROJECTION_PERSPECTIVE
	review.fov=65
	if not await snapshot(review,"frontage",Vector3(248.5,1.68,-250),Vector3(240,1.6,-330)):
		fail("Missing frontage streetscape");return
	if not await snapshot(review,"lamp-avenue",Vector3(249.4,1.68,-266),Vector3(241,2.5,-336)):
		fail("Missing pedestrian-height lamp avenue");return
	if not await snapshot(review,"bench",Vector3(129.2,1.68,-152.0),Vector3(131.0,1.2,-158)):
		fail("Missing matched bench render");return
	# Matched eye-level corner storefront: derive the exact same
	# source building and flank in both revisions without moving the player.
	var closest:Node3D
	var closest_distance:=INF
	for holder in city._sector_nodes.values():
		for block in holder.get_children():
			var parts:=String(block.name).split("_")
			if parts.size()!=5 or int(parts[4])==1:continue
			var distance:float=player.global_position.distance_squared_to(block.global_position)
			if distance<closest_distance:
				closest_distance=distance;closest=block
	if closest==null:fail("Missing source corner building");return
	var bay:=int(String(closest.name).split("_")[4])
	var normal:=Vector3(-1 if bay==0 else 1,0,0)
	var shape:BoxShape3D=closest.get_child(0).get_child(0).shape
	var facepoint:=closest.global_position+normal*shape.size.x*.5
	if not await snapshot(review,"corner-shop-eye-level",facepoint+normal*5+Vector3(0,1.68,3),facepoint+Vector3(0,1.5,0)):
		fail("Missing corner shop render");return
	if not await snapshot(review,"corner-shop-oblique",facepoint+normal*7+Vector3(0,1.68,-8),facepoint+Vector3(0,1.5,0)):
		fail("Missing oblique corner shop render");return
	closest=null;shape=null
	# Return control to the ordinary street camera and approach the
	# sidewalk using the actual keyboard route, not a staged player pose.
	review.fov=64
	paused=false
	for i in 3:await physics_frame
	key(KEY_W,true);key(KEY_D,true)
	for i in 56:await physics_frame
	key(KEY_D,false)
	for i in 125:await physics_frame
	key(KEY_W,false)
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var walking:=root.get_texture().get_image()
	if walking==null or walking.save_png(_output.path_join("sidewalk.png"))!=OK:
		fail("Missing real walking view");return
	print("GSA_OTA_CITY_CORNER_SHOP_RENDER_PASS ",JSON.stringify({"road_width_m":width,"avatar_visual_height_m":bounds.size.y,"car_collider_size_m":[collider_shape.shape.size.x,collider_shape.shape.size.y,collider_shape.shape.size.z],"road_edges_px":[[west.x,west.y],[east.x,east.y]],"camera":"native diagnostic views and normal gameplay","images":10}))
	review=null
	var old:=city.get_instance_id();player=null;car=null;camera=null;city=null;collider_shape=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(old):fail("City scene did not retire");return
	quit.call_deferred()

