extends Node
## Diagnostic-only route. Never run outside the temporary fresh-data invocation.

var _tree: SceneTree
var _rows: Dictionary={}
var _phase := ""
var _frame_us: Array[int] = []
var _last_us := 0
var _save_before: PackedStringArray

func _ready()->void:
	_run.call_deferred()

func _run()->void:
	_tree=get_tree()
	var test_root:=OS.get_environment("GSA_OTA_TEST_DATA")
	if test_root.is_empty() or test_root!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(test_root.path_join(".ota-depot-test-marker")):
		return _fail("Isolated test-data marker required")
	_save_before=DirAccess.get_files_at("user://")
	_tree.root.size=Vector2i(960,540)
	_tree.process_frame.connect(_frame)
	await _tree.process_frame
	var title:=_tree.current_scene
	if title==null or title.scene_file_path!="res://Title.tscn" or not title.get_node("Center/Content/Street").has_focus():
		return _fail("Expected normal title focus")
	_key(KEY_ENTER,true)
	await _tree.process_frame
	_key(KEY_ENTER,false)
	if _tree.current_scene==null or _tree.current_scene.scene_file_path!="res://street/street.tscn":
		await _tree.scene_changed
	var street:=_tree.current_scene
	var walker:=street.get_node("Walker") as CharacterBody3D
	var car=street.get_node("SurveyCar")
	await _wait(20)
	_begin("walking_idle")
	await _wait(120)
	_end()
	_begin("boarding")
	_key(KEY_E,true)
	await _wait(2)
	_key(KEY_E,false)
	var waited:=0
	while (not car.occupied or street.is_entering_survey_car()) and waited<240:
		await _wait(1)
		waited+=1
	if not car.occupied:
		return _fail("Ordinary E boarding did not seat player")
	_end()
	await _wait(15)
	_begin("survey_prompt")
	_key(KEY_F,true)
	await _wait(1)
	_key(KEY_F,false)
	await _wait(15)
	_end()
	var before:Vector3=car.global_position
	_begin("driving")
	_key(KEY_W,true)
	await _wait(100)
	_key(KEY_D,true)
	await _wait(25)
	_key(KEY_D,false)
	_key(KEY_W,false)
	_key(KEY_SPACE,true)
	await _wait(30)
	_key(KEY_SPACE,false)
	_end()
	_begin("capture")
	_key(KEY_C,true)
	await _wait(1)
	_key(KEY_C,false)
	await _wait(15)
	_end()
	var capture_text: String=street.get_node("HUD/StreetSurveyStatus").text
	if not capture_text.contains("2 image observation(s) saved.") or not capture_text.contains("6/12"):
		return _fail("Expected real saved capture with six reconstructed cells")
	print("GSA_PRIVATE_CAPTURE_ROUTE ",capture_text.replace("\n"," | "))
	var distance:=before.distance_to(car.global_position)
	if distance<3.0 or not car.occupied:
		return _fail("Diagnostic drive did not move the production survey car")
	print("GSA_PRIVATE_SIM_ROUTE ",JSON.stringify({"distance_m":distance,"frames":_tree.get_frame(),"phases":_rows}))
	_tree.quit(0)

func _begin(name:String)->void:
	_phase=name
	_rows[name]={}
	_frame_us=[]
	_last_us=0
	_tree.set_meta("private_sim_timing",{})

func _end()->void:
	var counters:Dictionary=_tree.get_meta("private_sim_timing")
	_tree.remove_meta("private_sim_timing")
	var serializable:Dictionary={}
	for key:String in counters:
		var row:Vector2i=counters[key]
		serializable[key]=[row.x,row.y]
	_rows[_phase]={"function_counts_us":serializable,"wall_frame_us":_frame_us}
	_phase=""

func _frame()->void:
	if _phase.is_empty():
		return
	var now:=Time.get_ticks_usec()
	if _last_us>0:_frame_us.append(now-_last_us)
	_last_us=now

func _key(code:Key,pressed:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _wait(n:int)->void:
	for i in n: await _tree.physics_frame

func _fail(message:String)->void:
	push_error(message)
	_tree.quit(1)
