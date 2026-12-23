extends SceneTree
## Diagnostic-only shadow attribution, never part of normal play or a quality change.
const SurveyCar = preload("res://street/survey_car.gd")
var _table: Dictionary = {}
var _shadows: Array[GeometryInstance3D] = []
var _original: Dictionary = {}
var _groups: Dictionary = {}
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
	_collect(scene)
	if not _census_only:
		await _view("drive")
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),false)
	assert(DirAccess.get_files_at("user://").is_empty() or not FileAccess.file_exists("user://depot-quarter-survey.json"))
	print("GSA_PRIVATE_SHADOW_PROFILE ",JSON.stringify(_table))
	print("GSA_PRIVATE_SHADOW_PROFILE_PASS")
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

func _set_mode(mode: String)->void:
	for mesh in _shadows:
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mode=="all" or mode==_groups[mesh] else _original[mesh]

func _view(name: String)->void:
	paused=true
	var samples:Array=[]
	# Alternate first/last order across walking and driving; every removed
	# group is bracketed by stock. These are attribution, not speedups.
	var sequence:=["humans","vehicles","static","all"] if name=="walk" else ["all","static","vehicles","humans"]
	if "--reverse-order" in OS.get_cmdline_user_args():sequence.reverse()
	for mode in sequence:
		samples.append(await _measure("stock"))
		samples.append(await _measure(mode))
	samples.append(await _measure("stock"))
	_set_mode("stock")
	await RenderingServer.frame_post_draw
	for mesh in _shadows:
		assert(mesh.cast_shadow==_original[mesh])
	paused=false
	_table[name]=samples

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
