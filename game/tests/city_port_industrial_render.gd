extends SceneTree
var output:=OS.get_environment("GSA_OTA_SCALE_CAPTURE")
func _initialize()->void:_run.call_deferred()
func fail(s:String)->void:push_error(s);quit(1)
func shot(camera:Camera3D,name:String,point:Vector3,target:Vector3)->bool:
	camera.global_position=point;camera.look_at(target);camera.make_current()
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.force_draw(true,0)
	var image:=root.get_texture().get_image()
	return image!=null and image.save_png(output.path_join(name+".png"))==OK
func _run()->void:
	if output.is_empty() or DisplayServer.get_name()=="headless":fail("Native Port review only");return
	change_scene_to_file("res://city/port_approach_preview.tscn");await scene_changed
	var city:=current_scene
	for i in 4:await physics_frame
	paused=true
	root.use_occlusion_culling=false
	var camera:=city.get_node("Camera") as Camera3D
	var picked:Array[Node3D]=[]
	var distances:Array[float]=[]
	# Use source lot names only, not candidate shop nodes, so baseline
	# chooses the same industrial facade / camera coordinates.
	for cell in city._sector_specs.keys():
		if cell.x<3 or cell.x>6 or cell.y<10 or cell.y>13:continue
		city._load_sector(cell)
		for block in city._sector_nodes[cell].get_children():
			var parts:=String(block.name).split("_")
			if int(parts[2])<7 or int(parts[4])==1:continue
			var style:=(int(parts[1])+int(parts[2])+int(parts[3]))%2
			while picked.size()<2:picked.append(null);distances.append(INF)
			var d:float=block.global_position.distance_squared_to(Vector3(480,0,-1196))
			if d<distances[style]:picked[style]=block;distances[style]=d
	if picked.size()!=2 or picked.any(func(p):return p==null):fail("Missing two Port source lot styles");return
	camera.fov=52
	for i in 2:
		var block:=picked[i]
		var bay:=int(String(block.name).split("_")[4])
		var normal:=Vector3(-1 if bay==0 else 1,0,0)
		var shape:BoxShape3D=block.get_child(0).get_child(0).shape
		var face:=block.global_position+normal*shape.size.x*.5
		if not await shot(camera,"port-industrial-"+str(i),face+normal*6+Vector3(0,1.68,3),face+Vector3(0,1.6,0)):
			fail("Missing Port close facade render");return
	print("GSA_OTA_PORT_INDUSTRIAL_RENDER_PASS ",picked[0].name," ",picked[1].name)
	quit.call_deferred()
