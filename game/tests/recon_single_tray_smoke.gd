extends SceneTree
const Sensor=preload("res://campaign/hist_01_raw_image.gd")

func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	root.size=Vector2i(960,540)
	var prior_3d:=root.disable_3d
	var rows:Array=[]
	var raw_images:Array[Image]=[]
	for i in 2:
		var fmt:=Image.FORMAT_RGB8 if i==0 else Image.FORMAT_RGBA8
		var image:=Image.create_empty(640,360,false,fmt)
		image.fill(Color8(35+i*90,70,140))
		image.fill_rect(Rect2i(40,20,300,210),Color8(210-i*50,145,35))
		rows.append(Sensor.from_render(image,Sensor.optical_pose(Vector3(20.125,0,0),0.0),"facade_01",
			1000+i,"hist01-capture-%04d"%(i+1),100).snapshot())
		var raw:=Image.new()
		assert(raw.load_png_from_buffer(rows.back().png)==OK)
		raw_images.append(raw)
	change_scene_to_file("res://Title.tscn");await scene_changed
	current_scene.get_node("StoryBriefing").grab_focus();await process_frame
	await tap(KEY_ENTER);assert(current_scene.scene_file_path=="res://campaign/story_briefing.tscn")
	await tap(KEY_TAB);await tap(KEY_ENTER);assert(current_scene.scene_file_path=="res://campaign/hist_01_recon.tscn")
	var desk:Control=current_scene.get_node("HUD/CustodyView")
	assert(desk.protect_local(rows).status=="protected")
	await tap(KEY_O);assert(desk.visible and not desk._from_office)
	var original:Image=desk._visible_pixels
	assert(original!=null and original.get_data()==raw_images[0].get_data())
	# Multi-input path is intentionally unchanged.
	await tap(KEY_K)
	assert(desk._thumbnail_original(rows[0])==null)
	assert_tile(desk,0,raw_images[0]);assert_tile(desk,1,raw_images[1])
	await tap(KEY_K)
	# Exclude the second photo. The selected but not currently displayed
	# photo must not borrow the wrong verified Image.
	await tap(KEY_RIGHT);await tap(KEY_S);await tap(KEY_K)
	assert(desk._tray_sources.size()==1 and desk._thumbnail_original(rows[0])==null)
	assert_tile(desk,0,raw_images[0])
	await tap(KEY_K);await tap(KEY_LEFT)
	original=desk._visible_pixels
	# The sole selected and displayed raw image can provide a detached copy.
	await tap(KEY_K)
	var copy:Image=desk._thumbnail_original(rows[0])
	assert(copy!=null and copy!=original and copy.get_data()==raw_images[0].get_data())
	copy.fill(Color.BLACK)
	assert(original.get_data()==raw_images[0].get_data())
	var wrong:Dictionary=rows[0].duplicate(true)
	wrong.png=rows[1].png
	assert(desk._thumbnail_original(wrong)==null and desk._thumbnail_original(rows[1])==null)
	assert_tile(desk,0,raw_images[0])
	await tap(KEY_K)
	assert(desk._tray_thumbs.is_empty() and desk._raw_revisits.is_empty() and desk._raw_recent.is_empty())
	assert(desk._records==rows and desk.selected_photo_ids()==["hist01-capture-0001"])
	original=null;copy=null
	var ref:=weakref(desk._visible_pixels) as WeakRef
	await tap(KEY_O)
	for i in 4:await process_frame
	assert(not desk.visible and desk._visible_pixels==null and ref.get_ref()==null)
	var scene_id:=current_scene.get_instance_id()
	desk=null
	unload_current_scene()
	# Allow actual scene/render-resource retirement before quitting a
	# fast fixed-FPS headless process. Do not print success before exit.
	var deadline:=Time.get_ticks_msec()+350
	for i in 4:await process_frame
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	if is_instance_id_valid(scene_id) or root.disable_3d!=prior_3d:
		push_error("Recon tray scene or overlay draw lease survived unload")
		quit(1);return
	print("GSA_OTA_RECON_SINGLE_TRAY_PASS 3")
	quit.call_deferred()

func assert_tile(desk:Control,index:int,raw:Image)->void:
	var tile:Control=desk.get_node("InputTray/Tiles").get_child(index)
	var expected:Image=raw.duplicate();expected.resize(320,180,Image.INTERPOLATE_BILINEAR)
	assert(tile.visible and tile.get_node("Image").texture.get_image().get_data()==expected.get_data())

func tap(code:Key)->void:
	var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=true
	Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	e=e.duplicate();e.pressed=false;Input.parse_input_event(e);Input.flush_buffered_events();await process_frame;await process_frame
