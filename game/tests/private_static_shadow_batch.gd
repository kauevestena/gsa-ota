extends SceneTree
## Diagnostic-only shadow attribution, never part of normal play or a quality change.
const SurveyCar = preload("res://street/survey_car.gd")
var _table: Dictionary = {}
var _shadows: Array[GeometryInstance3D] = []
var _original: Dictionary = {}
var _groups: Dictionary = {}
var _proxies: Array[MeshInstance3D]=[]
var _sources: Array[MeshInstance3D]=[]
var _census_only := "--census-only" in OS.get_cmdline_user_args()

func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	var test_root:=OS.get_environment("GSA_OTA_TEST_DATA")
	if test_root.is_empty() or test_root != OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(test_root.path_join(".ota-depot-test-marker")):
		_fail("isolated data required");return
	if not _census_only and DisplayServer.get_name()=="headless":
		_fail("rendering display required");return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	assert(current_scene.get_node("Center/Content/Street").has_focus())
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	if current_scene==null or current_scene.scene_file_path!="res://street/street.tscn":
		await scene_changed
	var scene:=current_scene
	await _hold(60)
	_collect(scene)
	_build_proxies(scene)
	if not _census_only:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		await _view("walk")
	_key(KEY_E,true)
	await _hold(2)
	_key(KEY_E,false)
	var car:=scene.get_node("SurveyCar") as SurveyCar
	for tick in 240:
		if car.occupied and not scene.is_entering_survey_car():break
		await physics_frame
	if not car.occupied:
		_fail("normal boarding failed");return
	var before:=car.global_position
	_key(KEY_W,true)
	await _hold(100)
	_key(KEY_D,true)
	await _hold(25)
	_key(KEY_D,false)
	_key(KEY_W,false)
	_key(KEY_SPACE,true)
	await _hold(30)
	_key(KEY_SPACE,false)
	assert(car.global_position.distance_to(before)>3.0)
	if not _census_only:
		await _view("drive")
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),false)
	assert(DirAccess.get_files_at("user://").is_empty() or not FileAccess.file_exists("user://depot-quarter-survey.json"))
	print("GSA_PRIVATE_STATIC_SHADOW_PROFILE ",JSON.stringify(_table))
	print("GSA_PRIVATE_STATIC_SHADOW_PROFILE_PASS")
	quit()

func _collect(scene: Node)->void:
	_shadows.clear();_groups.clear();_original.clear()
	var count:Dictionary={}
	for node in scene.find_children("*","GeometryInstance3D",true,false):
		var mesh:=node as GeometryInstance3D
		if mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not mesh.is_visible_in_tree():
			continue
		var top:=String(scene.get_path_to(mesh)).get_slice("/",0)
		var group: String
		if top in ["Pedestrians","Walker"]:group="humans"
		elif top.begins_with("Traffic") or top in ["SurveyCar","DepotServicePickup","DepotParkedWagon","DepotPanelVan"]:group="vehicles"
		else:group="static"
		_shadows.append(mesh);_original[mesh]=mesh.cast_shadow;_groups[mesh]=group
		count[group]=count.get(group,0)+1
	assert(count.size()==3,str(count))
	print("GSA_PRIVATE_SHADOW_COUNTS ",JSON.stringify(count))

func _build_proxies(scene: Node)->void:
	var groups:Dictionary={}
	for child in scene.find_children("*","MeshInstance3D",true,false):
		var m:=child as MeshInstance3D
		if m.mesh==null or m.mesh.get_surface_count()!=1 or m.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			continue
		var path:=String(scene.get_path_to(m))
		var top:=path.get_slice("/",0)
		if top in ["Walker","Pedestrians","SurveyCar","DepotPanelVan","DepotServicePickup","DepotParkedWagon"] or top.begins_with("Traffic"):
			continue
		if m.get_parent().get_parent()!=scene or m.skin!=null or m.transform!=Transform3D.IDENTITY:
			continue
		var mat:=m.get_active_material(0) as StandardMaterial3D
		if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.cull_mode!=BaseMaterial3D.CULL_BACK:
			continue
		var a:=m.mesh.surface_get_arrays(0)
		if a[Mesh.ARRAY_INDEX]==null or a[Mesh.ARRAY_NORMAL]==null:continue
		var key:=[m.get_parent(),m.layers]
		if not groups.has(key):groups[key]=[]
		groups[key].append(m)
	var triangles:=0
	for key in groups:
		var batch:Array=groups[key]
		if batch.size()<2:continue
		var verts:=PackedVector3Array()
		var normals:=PackedVector3Array()
		var indices:=PackedInt32Array()
		for m:MeshInstance3D in batch:
			var a:=m.mesh.surface_get_arrays(0)
			var offset:=verts.size()
			verts.append_array(a[Mesh.ARRAY_VERTEX])
			normals.append_array(a[Mesh.ARRAY_NORMAL])
			for idx:int in a[Mesh.ARRAY_INDEX]:indices.append(offset+idx)
			_sources.append(m)
		var arrays: Array=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=verts
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_INDEX]=indices
		var combined:=ArrayMesh.new()
		combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var read:=combined.surface_get_arrays(0)
		assert(read[Mesh.ARRAY_VERTEX]==verts and read[Mesh.ARRAY_NORMAL]==normals and read[Mesh.ARRAY_INDEX]==indices)
		var proxy:=MeshInstance3D.new()
		proxy.mesh=combined
		proxy.layers=key[1]
		proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		proxy.material_override=StandardMaterial3D.new()
		proxy.visible=false
		key[0].add_child(proxy)
		_proxies.append(proxy)
		triangles+=indices.size()/3
	assert(_sources.size()==30 and _proxies.size()==13 and triangles==648)
	print("GSA_PRIVATE_STATIC_SHADOW_SCOPE 30 13 648")

func _set_mode(mode:String)->void:
	var batched:=mode=="batched"
	for source in _sources:
		source.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if batched else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for proxy in _proxies:proxy.visible=batched

func _view(name:String)->void:
	paused=true
	var samples:Array=[]
	# Stock before/after each candidate with unchanged shadow depth inputs.
	for i in 2:
		samples.append(await _measure("stock"))
		samples.append(await _measure("batched"))
	samples.append(await _measure("stock"))
	var loop:=RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled=false
	_set_mode("stock")
	RenderingServer.force_draw(true,0.0)
	var stock:=root.get_texture().get_image()
	_set_mode("batched")
	RenderingServer.force_draw(true,0.0)
	var batched:=root.get_texture().get_image()
	_set_mode("stock")
	RenderingServer.force_draw(true,0.0)
	var repeat:=root.get_texture().get_image()
	RenderingServer.render_loop_enabled=loop
	assert(stock!=null and batched!=null and repeat!=null)
	var same:=stock.get_data()==batched.get_data()
	var stable:=stock.get_data()==repeat.get_data()
	print("GSA_PRIVATE_STATIC_SHADOW_PIXELS ",name," ",same," ",stable)
	for source in _sources:assert(source.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	for proxy in _proxies:assert(not proxy.visible)
	paused=false
	_table[name]={"rows":samples,"same_pixels":same,"stable_stock":stable}

func _measure(mode: String)->Dictionary:
	_set_mode(mode)
	for i in 16:await RenderingServer.frame_post_draw
	var wall:Array[int]=[]
	var setup:Array[float]=[]
	var cpu:Array[float]=[]
	var gpu:Array[float]=[]
	var counts:Array[int]=[]
	var objects:Array[int]=[]
	var primitives:Array[int]=[]
	var before:=Time.get_ticks_usec()
	for i in 48:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		wall.append(now-before);before=now
		setup.append(RenderingServer.get_frame_setup_time_cpu())
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		counts.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		objects.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
		primitives.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	assert(wall.size()==48 and counts.max()>0)
	return {"mode":mode,"frame_wall_us":wall,"setup_cpu_ms":setup,"viewport_cpu_ms":cpu,"viewport_gpu_ms":gpu,"draws":counts,"objects":objects,"primitives":primitives}

func _key(code: Key,pressed: bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code;e.physical_keycode=code;e.pressed=pressed
	Input.parse_input_event(e);Input.flush_buffered_events()

func _hold(n: int)->void:
	for i in n: await physics_frame

func _fail(message: String)->void:
	push_error(message)
	quit(1)
