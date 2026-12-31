extends SceneTree
const Pedestrian=preload("res://street/pedestrian.gd")
var _output:=OS.get_environment("GSA_OTA_CITY_CAPTURE")
func _initialize()->void:
	_run.call_deferred()
func fail(msg:String)->void:
	push_error(msg);quit(1)
func key(k:Key,on:bool)->void:
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	var parent:=current_scene.get_node("CityPedestrians")
	var walkers:Array[Pedestrian]=[]
	var variants:Dictionary={}
	for actor in parent.get_children():
		if not actor is Pedestrian:
			fail("City citizen must reuse live pedestrian rig");return
		walkers.append(actor);variants[actor.variant]=true
	if walkers.size()!=10 or variants.size()!=5:
		fail("Expected ten live citizens across all five original OTA resident variants");return
	var player:CharacterBody3D=current_scene.get_node("Walker")
	var camera:Camera3D=current_scene.get_node("Camera")
	RenderingServer.render_loop_enabled=false
	# Move the actual player from the starting car to the nearby sidewalk
	# using normal keyboard control, then approach a moving resident.
	key(KEY_W,true);key(KEY_D,true)
	for i in 56:await physics_frame
	key(KEY_D,false)
	for i in 125:await physics_frame
	key(KEY_W,false)
	var near:=INF
	var in_frame:=false
	for a in walkers:
		var d:=a.global_position.distance_to(player.global_position)
		var face:=a.global_position+Vector3.UP*1.5
		if d<near and not camera.is_position_behind(face) and root.get_visible_rect().has_point(camera.unproject_position(face)):
			near=d;in_frame=true
	if not in_frame or near>7.0:
		fail("Normal walking route did not approach a visible resident: "+str(near));return
	if not _output.is_empty():
		RenderingServer.force_draw(true,0.0)
		var image:=root.get_texture().get_image()
		if image==null or image.save_png(_output.path_join("city-resident-normal-distance.png"))!=OK:
			fail("Could not capture live city resident");return
	var travel:Array[float]=[]
	var last:Array[Vector3]=[]
	for a in walkers:travel.append(0.0);last.append(a.position)
	for tick in 1800:
		await process_frame
		for i in walkers.size():
			var a:=walkers[i]
			var p:=a.position
			# The out-and-back route stays in its own 3.5 m sidewalk
			# strip; no pedestrian crossing is introduced by this stage.
			var ab:=a.finish-a.start
			var t:=clampf((p-a.start).dot(ab)/ab.length_squared(),0.0,1.0)
			if p.distance_to(a.start+t*ab)>.65:
				fail("Resident left the authored sidewalk "+str([a.name,p]));return
			travel[i]+=p.distance_to(last[i]);last[i]=p
	var moving:=0
	for distance in travel:
		if distance>20:moving+=1
	if moving<9:
		fail("Insufficient active city walking "+str(travel));return
	RenderingServer.render_loop_enabled=true
	print("GSA_OTA_CITY_PEDESTRIAN_ROUTES_PASS ",walkers.size()," ",variants.size()," ",moving," ",snappedf(near,.1))
	# Normal transition retires all city residents and their references.
	var street_id:=current_scene.get_instance_id()
	walkers.clear()
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(street_id):fail("City pedestrian scene failed to retire");return
	print("GSA_OTA_CITY_PEDESTRIAN_NORMAL_EXIT_PASS")
	quit.call_deferred()
