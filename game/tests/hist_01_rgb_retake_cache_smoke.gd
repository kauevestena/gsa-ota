extends SceneTree
const Sensor=preload("res://campaign/hist_01_raw_image.gd")
const RGB=preload("res://campaign/hist_01_rgb_readout.gd")
func _initialize():
	_run.call_deferred()

func _run() -> void:
	root.size=Vector2i(960,540)
	var a:=Image.create_empty(640,360,false,Image.FORMAT_RGBA8)
	a.fill(Color8(12,34,56,255))
	var b:=Image.create_empty(640,360,false,Image.FORMAT_RGBA8)
	b.fill(Color8(100,200,255,255))
	var c:=Image.create_empty(640,360,false,Image.FORMAT_RGB8)
	c.fill(Color8(255,255,255))
	var poses: Array[Transform3D]=[Sensor.optical_pose(Vector3(20.125,0,0)),Sensor.optical_pose(Vector3(20.375,0,0))]
	var first:Array=[]
	for i in 3:
		var image:=a if i<2 else b
		var record:=Sensor.from_render(image,poses[i%2],"facade_01",1000+i,"hist01-capture-%04d"%(i+1),100)
		first.append(record.snapshot())
	assert(first[0].png==first[1].png and first[0].metadata.pose!=first[1].metadata.pose)
	var second:Array=[Sensor.from_render(c,poses[0],"facade_01",1100,"hist01-capture-0001",200).snapshot()]
	change_scene_to_file("res://Title.tscn");await scene_changed
	current_scene.get_node("StoryBriefing").grab_focus();await process_frame
	await tap(KEY_ENTER)
	await tap(KEY_TAB);await tap(KEY_ENTER)
	assert(current_scene.scene_file_path=="res://campaign/hist_01_recon.tscn")
	var desk:Control=current_scene.get_node("HUD/CustodyView")
	assert(desk.protect_local(first).status=="protected")
	assert(desk.protect_local(second).status=="protected")
	await tap(KEY_O)
	assert(desk._records==second)
	await tap(KEY_I)
	assert(desk._measurement==RGB.measure(c) and desk._rgb_by_capture.size()==1)
	await tap(KEY_I)
	await tap(KEY_UP)
	assert(desk._records==first and desk._rgb_by_capture.is_empty())
	var selected:Array=desk.selected_photo_ids()
	assert(selected.size()==3)
	await tap(KEY_I)
	assert(desk._measurement==RGB.measure(a) and desk._rgb_by_capture.size()==1)
	var cache_key:String=first[0].metadata.png_sha256
	var cached: Dictionary=desk._rgb_by_capture[cache_key]
	assert(cached.png==first[0].png and cached.measurement==RGB.measure(a))
	await tap(KEY_I);await tap(KEY_RIGHT);await tap(KEY_I)
	assert(desk._measurement==cached.measurement and desk._rgb_by_capture.size()==1 and desk._records==first)
	# Simulate a stale derived entry with the same cache key but wrong
	# bytes. The protected packet itself is never modified.
	await tap(KEY_I);await tap(KEY_RIGHT)
	var bkey:String=first[2].metadata.png_sha256
	desk._rgb_by_capture[bkey]={"png":first[0].png,"measurement":cached.measurement}
	desk._rgb_recent.append(bkey)
	await tap(KEY_I)
	assert(desk._measurement==RGB.measure(b) and desk._rgb_by_capture[bkey].png==first[2].png)
	await tap(KEY_I)
	assert(desk.selected_photo_ids()==selected and desk._records==first)
	await tap(KEY_DOWN);await tap(KEY_I)
	assert(desk._records==second and desk._measurement==RGB.measure(c) and desk._rgb_by_capture.size()==1)
	await tap(KEY_I);await tap(KEY_O)
	assert(not desk.visible and desk._rgb_by_capture.is_empty())
	print("GSA_OTA_HIST01_RGB_RETAKE_CACHE_SCOPE_PASS 3 2")
	unload_current_scene();await process_frame;quit()

func tap(code: Key) -> void:
	var key:=InputEventKey.new()
	key.keycode=code;key.physical_keycode=code;key.pressed=true
	Input.parse_input_event(key);Input.flush_buffered_events();await process_frame
	key=key.duplicate();key.pressed=false
	Input.parse_input_event(key);Input.flush_buffered_events();await process_frame
