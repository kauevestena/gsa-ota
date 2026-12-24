extends SceneTree
const Sensor=preload("res://campaign/hist_01_raw_image.gd")
const Mask=preload("res://campaign/hist_01_mask_preview.gd")
const Readout=preload("res://campaign/hist_01_rgb_readout.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size=Vector2i(960,540)
	var batches: Array=[]
	for copy in 2:
		var rows:Array=[]
		for i in 2:
			var format:=Image.FORMAT_RGB8 if i==0 else Image.FORMAT_RGBA8
			var image:=Image.create_empty(640,360,false,format)
			image.fill(Color8(35+copy*50,70+i*60,140))
			image.fill_rect(Rect2i(21,15,430,190),Color8(145,210,25+copy*30))
			rows.append(Sensor.from_render(image,Sensor.optical_pose(Vector3(20.125,0,0),0.0),"facade_01",
				1000+copy*10+i,"hist01-capture-%04d"%(i+1),100).snapshot())
		batches.append(rows)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("StoryBriefing").grab_focus()
	await process_frame
	await _tap(KEY_ENTER)
	assert(current_scene.scene_file_path=="res://campaign/story_briefing.tscn")
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	assert(current_scene.scene_file_path=="res://campaign/hist_01_recon.tscn")
	var desk: Control=current_scene.get_node("HUD/CustodyView")
	for batch in batches:
		assert(desk.protect_local(batch).status=="protected")
	await _tap(KEY_O)
	assert(desk.visible and not desk._from_office and desk._records==batches[1])
	for batch in [1,0]:
		assert(desk._records==batches[batch])
		var selection:Array=desk.selected_photo_ids()
		for i in 2:
			var raw:=Image.new()
			assert(raw.load_png_from_buffer(batches[batch][i].png)==OK)
			var before:=raw.get_data()
			var visible:Image=desk._visible_pixels
			assert(visible!=null and visible.get_data()==before and visible.get_size()==Vector2i(640,360))
			var ref: WeakRef=weakref(visible)
			# Both readers receive the same verified, immutable CPU source.
			await _tap(KEY_I)
			assert(desk.get_node("RGBPanel").visible and desk._measurement==Readout.measure(raw))
			await _tap(KEY_I)
			await _tap(KEY_M)
			var preview:Control=desk.get_node("MaskPreview")
			assert(preview.visible and preview._source==visible and not preview._allow_keep)
			await _tap(KEY_ENTER)
			await _tap(KEY_RIGHT)
			await _tap(KEY_DOWN)
			await _tap(KEY_ENTER)
			assert(preview._applied)
			assert(preview.get_node("Image").texture.get_image().get_data()==Mask.masked_copy(raw,preview._applied_bounds).get_data())
			assert(visible.get_data()==before and preview._source.get_data()==before)
			await _tap(KEY_M)
			assert(not preview.visible and preview._source==null)
			assert(desk._raw_revisits.is_empty() and desk._raw_recent.is_empty())
			assert(desk._records==batches[batch] and desk.selected_photo_ids()==selection)
			visible=null
			if i==0:
				await _tap(KEY_RIGHT)
			elif batch==1:
				await _tap(KEY_UP)
			else:
				await _tap(KEY_O)
			for frame in 4:await process_frame
			assert(ref.get_ref()==null,"Prior Recon image was retained after switching or closing")
	assert(desk._visible_pixels==null and not desk.visible and desk._raw_revisits.is_empty())
	assert(desk.open_local(true,true) and desk._from_office and desk._visible_pixels!=null)
	await _tap(KEY_RIGHT)
	assert(desk._visible_pixels!=null and desk._raw_revisits.size()<=2 and desk._raw_recent.size()<=2)
	await _tap(KEY_O)
	assert(desk._visible_pixels==null and desk._raw_revisits.is_empty())
	print("GSA_OTA_RECON_VISIBLE_PIXELS_PASS 4 2")
	unload_current_scene()
	await process_frame
	quit()

func _tap(code: Key) -> void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame
	e=e.duplicate()
	e.pressed=false
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame
	await process_frame
