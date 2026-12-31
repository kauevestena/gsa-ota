extends SceneTree
const VIEW := Vector2i(960,540)
const Art = preload("res://street/street_vehicle_art.gd")
const PAINT := Color("#826f58")
var _census := "--census-only" in OS.get_cmdline_user_args()
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")
class Stock extends "res://street/street_vehicle_builder.gd":
	func _parked_wagon_front_plate_enabled() -> bool:
		return false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size=VIEW
	var bank:=Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	var key:=[Art.Style.WAGON,PAINT,true]
	var old_mesh: ArrayMesh
	var new_mesh: ArrayMesh
	if bank.size()!=5:
		_fail("Five exact stock fleet rows required");return
	for variant in bank:
		var a:=Stock.new()._surface_arrays(variant[0],variant[1],variant[2])
		var b:=Art.new()._surface_arrays(variant[0],variant[1],variant[2])
		if var_to_bytes(b)!=var_to_bytes(bank[variant]):
			_fail("Baked fleet diverged");return
		if variant!=key:
			if var_to_bytes(a)!=var_to_bytes(b):
				_fail("Unrelated stock car changed");return
			continue
		if not _scope(a,b):
			_fail("Plate altered original geometry");return
		var before:=Art._make_mesh_instance(a);old_mesh=before.mesh;before.free()
		var after:=Art._make_mesh_instance(b);new_mesh=after.mesh;after.free()
		if old_mesh.get_aabb()!=new_mesh.get_aabb():
			_fail("Plate changed estate bounds");return
	if not old_mesh or not new_mesh or var_to_bytes(Stock.new()._surface_arrays(Art.Style.WAGON,PAINT,false))!=var_to_bytes(Art.new()._surface_arrays(Art.Style.WAGON,PAINT,false)):
		_fail("Ordinary wagon changed");return
	print("GSA_OTA_PARKED_WAGON_FRONT_PLATE_SCOPE_PASS 4")
	if _scope_only:quit();return
	if DisplayServer.get_name()=="headless" and not _census:
		_fail("Native renderer required");return
	for east: bool in [true,false]:
		if not await _route(east,old_mesh,new_mesh):
			_fail("No ordinary front plate view");return
		var id:=current_scene.get_instance_id()
		RenderingServer.render_loop_enabled=true
		_key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
		if current_scene.scene_file_path!="res://Title.tscn":
			_fail("Title exit missing");return
		if not _census:
			await RenderingServer.frame_post_draw
			var stop:=Time.get_ticks_msec()+300
			while Time.get_ticks_msec()<stop:await process_frame
		for i in 4:await process_frame
		if is_instance_id_valid(id):
			_fail("Street scene did not retire");return
	print("GSA_OTA_PARKED_WAGON_FRONT_PLATE_FRAMING_PASS 2" if _census else "GSA_OTA_PARKED_WAGON_FRONT_PLATE_NATIVE_PASS 2")
	quit.call_deferred()

func _scope(a:Array,b:Array)->bool:
	var old:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var fresh:PackedInt32Array=b[Mesh.ARRAY_INDEX]
	if fresh.size()!=old.size()+12:return false
	for field in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_INDEX]:
		if a[field]!=b[field].slice(0,a[field].size()):return false
	for i in range(old.size(),fresh.size()):
		var k:int=fresh[i]
		var p:Vector3=b[Mesh.ARRAY_VERTEX][k]
		if absf(p.x)>.152 or p.y<-.133 or p.y>-.070 or p.z< -1.9581 or p.z> -1.9569:
			return false
		if b[Mesh.ARRAY_TEX_UV2][k]!=Art.SHELL_TAG or b[Mesh.ARRAY_NORMAL][k].dot(Vector3.FORWARD)<.999 or b[Mesh.ARRAY_COLOR][k].a!=1.0:
			return false
	return true

func _route(east:bool,stock:ArrayMesh,trial:ArrayMesh)->bool:
	change_scene_to_file("res://Title.tscn");await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():return false
	_key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
	var actor:CharacterBody3D=current_scene.get_node("Walker")
	var car:StaticBody3D=current_scene.get_node("DepotParkedWagon")
	var shell:MeshInstance3D=car.get_node("StationWagon")
	var live:=shell.mesh as ArrayMesh
	if var_to_bytes(live.surface_get_arrays(0))!=var_to_bytes(trial.surface_get_arrays(0)):return false
	var shape:=car.get_child(car.get_child_count()-1) as CollisionShape3D
	if shape==null or not shape.shape is BoxShape3D or shape.shape.size!=Vector3(1.898,1.432,3.916):return false
	var camera:=root.get_camera_3d()
	RenderingServer.render_loop_enabled=false
	var wanted:=20.0 if east else 13.75
	_key(KEY_D,true)
	for i in 560:
		await physics_frame
		if actor.global_position.x>=wanted:break
	_key(KEY_D,false)
	if absf(actor.global_position.x-wanted)>.4:return false
	_key(KEY_W,true)
	var name:="east" if east else "west"
	for tick in 530:
		await physics_frame
		if tick%3!=0 or not actor.is_on_floor():continue
		var center:=shell.to_global(Vector3(0,-.10,-1.958))
		var distance:=center.distance_to(camera.global_position)
		var forward:=(-shell.global_basis.z).normalized()
		var incidence:=forward.dot(center.direction_to(camera.global_position))
		if distance<3.0 or distance>10.0 or incidence<.35:continue
		var query:=PhysicsRayQueryParameters3D.create(center+forward*.05,camera.global_position)
		query.exclude=[car.get_rid(),actor.get_rid()]
		if not car.get_world_3d().direct_space_state.intersect_ray(query).is_empty():continue
		var rect:=Rect2(camera.unproject_position(center),Vector2.ONE)
		for x:float in [-.151,.151]:
			for y:float in [-.132,-.071]:
				rect=rect.expand(camera.unproject_position(shell.to_global(Vector3(x,y,-1.958))))
		if rect.size.x<10 or rect.size.y<3 or not Rect2(Vector2.ZERO,VIEW).grow(-15).encloses(rect):continue
		if _census:
			_key(KEY_W,false)
			print("GSA_OTA_PARKED_WAGON_FRONT_PLATE_FRAME ",JSON.stringify([tick,name,distance,incidence,str(rect)]))
			return true
		shell.mesh=stock;var a:=_snapshot()
		shell.mesh=live;var b:=_snapshot()
		shell.mesh=stock;var again:=_snapshot()
		shell.mesh=live
		if a==null or b==null or again==null or a.get_data()!=again.get_data():continue
		var before:=a.get_data();var after:=b.get_data()
		if before.size()!=after.size():continue
		var stride:=before.size()/(VIEW.x*VIEW.y)
		var strong:=0;var outside:=0
		var region:=Rect2i(rect.grow(4))
		for i in VIEW.x*VIEW.y:
			var at:=i*stride
			var delta:=maxi(absi(before[at]-after[at]),maxi(absi(before[at+1]-after[at+1]),absi(before[at+2]-after[at+2])))
			if delta==0:continue
			if not region.has_point(Vector2i(i%VIEW.x,i/VIEW.x)):outside+=1
			elif delta>=4:strong+=1
		if outside!=0 or strong<15:continue
		if _out.is_empty() or a.save_png(_out.path_join("wagon-front-plate-"+name+"-before.png"))!=OK or b.save_png(_out.path_join("wagon-front-plate-"+name+"-after.png"))!=OK:
			_key(KEY_W,false);return false
		_key(KEY_W,false)
		print("GSA_OTA_PARKED_WAGON_FRONT_PLATE_RGB ",JSON.stringify([tick,name,distance,incidence,strong,outside]))
		return true
	_key(KEY_W,false)
	return false

func _snapshot()->Image:
	RenderingServer.force_draw(true,0.0)
	return root.get_texture().get_image()

func _key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new()
	event.keycode=code;event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func _fail(reason:String)->void:
	printerr("Wagon front plate: "+reason);quit(1)
