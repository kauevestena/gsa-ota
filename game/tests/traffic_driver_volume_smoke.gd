extends SceneTree
const VIEW:=Vector2i(960,540)
const Glass=preload("res://street/street_traffic_glass.gd")
const Pickup=preload("res://street/street_service_pickup.gd")
var _census: bool="--framing-only" in OS.get_cmdline_user_args()
var _evidence:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
const SOUTH:=[[KEY_S,90],[0,2280],[KEY_D,125],[0,2280],[KEY_D,186],[0,2280]]
func _initialize(): run.call_deferred()
func key(code: Key, pressed: bool):
	var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=pressed;Input.parse_input_event(e);Input.flush_buffered_events()
func pose(point: Vector3, shell: MeshInstance3D) -> Vector3:
	var roll: Variant=shell.get_instance_shader_parameter(&"chassis_lean_basis")
	var pitch: Variant=shell.get_instance_shader_parameter(&"chassis_pitch_basis")
	if roll is Vector2:
		var f:=Vector2(point.x,point.y+.22);point.x=f.x*roll.x-f.y*roll.y;point.y=f.x*roll.y+f.y*roll.x-.22
	if pitch is Vector2:
		var f:=Vector2(point.y+.22,point.z);point.y=f.x*pitch.x-f.y*pitch.y-.22;point.z=f.x*pitch.y+f.y*pitch.x
	return point
func locate(arr: Array,p: Vector2) -> Vector3:
	var idx: PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	var uv: PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
	var v: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	for i in range(0,idx.size(),3):
		var ia:=idx[i];var ib:=idx[i+1];var ic:=idx[i+2]
		var a:=uv[ia];var b:=uv[ib];var c:=uv[ic]
		if not (a.x<.25 and b.x<.25 and c.x<.25 and a.y<.25 and b.y<.25 and c.y<.25): continue
		var den: float=(b-a).cross(c-a)
		if absf(den)<1e-8: continue
		var w: float=(p-a).cross(c-a)/den
		var z: float=(b-a).cross(p-a)/den
		if w>=-0.00001 and z>=-0.00001 and w+z<=1.00001:
			return v[ia]+w*(v[ib]-v[ia])+z*(v[ic]-v[ia])
	return Vector3.INF
func visible(from: Vector3,to: Vector3,car: CharacterBody3D,actor: CharacterBody3D)->bool:
	var q:=PhysicsRayQueryParameters3D.create(from,to)
	q.exclude=[car.get_rid(),actor.get_rid()]
	return car.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
func run() -> void:
	root.size=VIEW
	var stock_atlas:=Glass._with_sedan_grips(Glass._with_sedan_sill(Glass._legacy_moving_image(false)))
	var stock_cabin:=Image.create_empty(32,32,false,Image.FORMAT_RGB8)
	for x in 32:
		for y in 32:
			stock_cabin.set_pixel(x,y,Glass._color(Glass.Pane.FRONT,(Vector2(x,y)+Vector2(.5,.5))/32.0,true,false,false,false))
	stock_cabin.generate_mipmaps()
	var new_atlas:=Glass.atlas().get_image()
	var new_cabin: Image=Glass._atlas_painter().front_cabin_image(false)
	if not scope(stock_atlas,new_atlas,48) or not scope(stock_cabin,new_cabin,46):
		return fail("Driver volume changed beyond its front pane")
	if sha(Glass.empty_cabin_atlas().get_image().get_data())!="38ab247895720bac9cf1942e8e0e39457cca5486929c1a7dfa2a54bee467fde0" or sha(Glass.parked_panelvan_atlas().get_image().get_data())!="18979af715f65468665ded10984fd48975084ca37021f9c300b1b30cc4c0d252":
		return fail("Parked atlas bytes changed")
	for x in 32:
		for y in 19:
			if new_atlas.get_pixel(x,y)!=new_cabin.get_pixel(x,y):
				return fail("Shared front and dedicated upper pane differ")
	var coarse:=stock_atlas.get_mipmap_offset(4)
	if stock_atlas.get_data().slice(coarse)!=new_atlas.get_data().slice(coarse):
		return fail("Shared distant driver mip levels changed")
	var pickup:=Pickup._build_pickup_atlas_bytes(new_atlas)
	if sha(pickup)!="69d153477bb3c1a9cfbbe89c97fab0e266947cfc0b6f360cdc74dc888b14689d" or Pickup._read_pickup_atlas(new_atlas)!=pickup:
		return fail("Parked pickup original atlas and baked bytes changed")
	print("GSA_OTA_TRAFFIC_DRIVER_PICKUP_ATLAS_EXACT_PASS")
	print("GSA_OTA_TRAFFIC_DRIVER_VOLUME_SCOPE_PASS 48 46")
	if not _census and DisplayServer.get_name()=="headless": return fail("Native renderer required")
	var stock_texture:=ImageTexture.create_from_image(stock_atlas)
	stock_cabin.clear_mipmaps()
	Glass._atlas_painter().paint_rearview_mirror(stock_cabin)
	stock_cabin.generate_mipmaps()
	var stock_front:=ImageTexture.create_from_image(stock_cabin)
	change_scene_to_file("res://Title.tscn");await scene_changed
	key(KEY_ENTER,true);await process_frame;key(KEY_ENTER,false);await scene_changed
	var actor:=current_scene.get_node("Walker") as CharacterBody3D
	var camera:=root.get_camera_3d()
	var cars=[]
	var native_hits: Dictionary={}
	for path in ["TrafficWest/TrafficHatchback","TrafficEast/TrafficSedan","TrafficDockVan/TrafficDelivery"]:
		var shell:=current_scene.get_node(path) as MeshInstance3D
		var car:=shell.get_parent() as CharacterBody3D
		var arr:=shell.mesh.surface_get_arrays(0)
		var points: Array[Vector3]=[]
		for x: float in [7,15]:
			for y: float in [13,25]:
				points.append(locate(arr,Vector2(x,y)/128.0))
		if points.any(func(p):return not p.is_finite()):return fail("Cannot map pane region")
		var live:=shell.material_override as ShaderMaterial
		if live==null or shell.get_instance_shader_parameter(&"traffic_front_cabin")!=true or live.get_shader_parameter(&"front_cabin")!=Glass.front_cabin():
			return fail("Live front-cabin role missing")
		var old:=live.duplicate() as ShaderMaterial
		old.set_shader_parameter(&"front_cabin",stock_front)
		old.set_shader_parameter(&"albedo_atlas",stock_texture)
		cars.append([path,car,shell,points,locate(arr,Vector2(11,17)/128.0),car.global_position,live,old])
	var sunlight:=Vector3.ZERO
	for n in current_scene.get_children():
		if n is DirectionalLight3D and n.shadow_enabled:sunlight=n.global_basis.z
	var found:={}
	var tick:=0
	RenderingServer.render_loop_enabled=false
	for command: Array in SOUTH:
		if not _census and native_hits.size()>=2: break
		if command[0]!=0:key(command[0],true)
		for _i in command[1]:
			await physics_frame;tick+=1
			for item: Array in cars:
				var car: CharacterBody3D=item[1];var shell: MeshInstance3D=item[2]
				var moved:=car.global_position.distance_to(item[5]);item[5]=car.global_position
				if tick%3 or moved*60.0<.5 or not actor.is_on_floor():continue
				var c: Vector3=car.to_global(pose(item[4],shell))
				var out: Vector3=-car.global_basis.z
				var d:=camera.global_position.distance_to(c)
				if d<3.5 or d>10.0 or out.dot(c.direction_to(camera.global_position))<.53:continue
				if out.dot(sunlight)<.10 or not visible(c+out*.025,camera.global_position,car,actor):continue
				var label: String="sun" if visible(c+out*.025,c+sunlight*44.0,car,actor) else "shade"
				var rect:=Rect2()
				for p:Vector3 in item[3]:
					var world:=car.to_global(pose(p,shell))
					if camera.is_position_behind(world):continue
					var v:=camera.unproject_position(world)
					rect=Rect2(v,Vector2.ONE) if rect==Rect2() else rect.expand(v)
				if rect.get_area()<250 or not Rect2(Vector2.ZERO,VIEW).grow(-12).encloses(rect):continue
				var k: String=item[0]+":"+label
				if not _census and item[0]=="TrafficDockVan/TrafficDelivery" and not native_hits.has(label):
					if compare(shell,item[6],item[7],Rect2i(rect.grow(5.0)),label,tick):
						native_hits[label]=true
				if not found.has(k) or rect.get_area()>found[k][0]:
					found[k]=[rect.get_area(),tick,d,rect.size.x,rect.size.y]
			if not _census and native_hits.size()>=2: break
		if command[0]!=0:key(command[0],false)
	RenderingServer.render_loop_enabled=true
	print("GSA_OTA_TRAFFIC_DRIVER_VOLUME_FRAMING ",JSON.stringify(found))
	if _census:
		if not found.has("TrafficDockVan/TrafficDelivery:sun") or not found.has("TrafficDockVan/TrafficDelivery:shade"):
			return fail("Both ordinary front-pane lighting views required")
	else:
		if native_hits.size()!=2:return fail("Need actual scoped native images under both conditions")
		var audio:=actor._footsteps as AudioStreamPlayer3D
		var until:=Time.get_ticks_msec()+800
		while audio.playing and Time.get_ticks_msec()<until:
			OS.delay_msec(4);await process_frame
		if audio.playing:return fail("Final footstep did not finish")
	unload_current_scene()
	for i in 4: await process_frame
	if not _census: await RenderingServer.frame_post_draw
	print("GSA_OTA_TRAFFIC_DRIVER_VOLUME_FRAMING_PASS 2" if _census else "GSA_OTA_TRAFFIC_DRIVER_VOLUME_NATIVE_PASS 2")
	quit()
func fail(s: String) -> void:push_error(s);quit(1)


func sha(data: PackedByteArray) -> String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(data);return h.finish().hex_encode()
func scope(a: Image,b: Image,expected: int)->bool:
	var n:=0
	for x in a.get_width():
		for y in a.get_height():
			if a.get_pixel(x,y)==b.get_pixel(x,y):continue
			if x<8 or x>14 or y<14 or y>24:return false
			n+=1
	return n==expected
func snapshot()->Image:
	RenderingServer.force_draw(true,0.0)
	return root.get_texture().get_image()
func compare(shell: MeshInstance3D,live: ShaderMaterial,old: ShaderMaterial,crop: Rect2i,light: String,tick: int)->bool:
	shell.material_override=old
	var a:=snapshot()
	shell.material_override=live
	var b:=snapshot()
	shell.material_override=old
	var aa:=snapshot()
	shell.material_override=live
	if a==null or b==null or aa==null or a.get_data()!=aa.get_data():return false
	var av:=a.get_data();var bv:=b.get_data()
	if av.size()!=bv.size() or av.is_empty():return false
	var channels:=av.size()/(VIEW.x*VIEW.y)
	var count:=0;var outside:=0;var peak:=0
	for i in VIEW.x*VIEW.y:
		var j:=i*channels;var delta:=maxi(absi(av[j]-bv[j]),maxi(absi(av[j+1]-bv[j+1]),absi(av[j+2]-bv[j+2])))
		if delta==0:continue
		if not crop.has_point(Vector2i(i%VIEW.x,i/VIEW.x)):outside+=1
		if delta>=3:count+=1
		peak=maxi(peak,delta)
	if outside>0 or count<12 or peak<5:return false
	if not _evidence.is_empty():
		var path:=_evidence.path_join("traffic-driver-volume-"+light)
		if a.save_png(path+"-before.png")!=OK or b.save_png(path+"-after.png")!=OK:return false
	print("GSA_OTA_TRAFFIC_DRIVER_VOLUME_RASTER ",JSON.stringify([light,tick,count,outside,peak]))
	return true
