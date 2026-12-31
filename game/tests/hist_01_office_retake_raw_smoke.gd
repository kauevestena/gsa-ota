extends SceneTree
const Sensor=preload("res://campaign/hist_01_raw_image.gd")
const Store=preload("res://campaign/hist_01_evidence_store.gd")
func _initialize():run.call_deferred()
func run():
	root.size=Vector2i(960,540)
	var a:=Image.create_empty(640,360,false,Image.FORMAT_RGBA8)
	a.fill(Color8(22,45,88,255))
	var b:=Image.create_empty(640,360,false,Image.FORMAT_RGB8)
	b.fill(Color8(82,45,22))
	var rows:Array=[]
	for i in 3:
		var image:=a if i<2 else b
		var record:=Sensor.from_render(image,Sensor.optical_pose(Vector3(20.125+i*0.25,0,0)),"facade_01",1000+i,"hist01-capture-%04d"%(i+1),100)
		rows.append(record.snapshot())
	assert(rows[0].png==rows[1].png and rows[0].metadata.pose!=rows[1].metadata.pose)
	change_scene_to_file("res://Title.tscn");await scene_changed
	current_scene.get_node("StoryBriefing").grab_focus();await process_frame
	await tap(KEY_ENTER);await tap(KEY_TAB);await tap(KEY_ENTER)
	var desk:Control=current_scene.get_node("HUD/CustodyView")
	assert(desk.protect_local(rows).status=="protected")
	var stored:=Store.load_slot(1)
	assert(stored.status=="verified" and stored.records==rows)
	var cart:Node3D=current_scene.get_node("Cart")
	Engine.time_scale=12.0
	key(KEY_D,true)
	for i in 285:await physics_frame
	key(KEY_D,false);await physics_frame;Engine.time_scale=1.0;await physics_frame
	assert(cart.position==Vector3(232,0,0))
	await tap(KEY_SPACE)
	assert(desk.visible and desk._from_office and desk._records==rows)
	var texture:Texture2D=desk.get_node("Image").texture
	var raw:Image=desk._visible_pixels
	assert(raw.get_data()==a.get_data())
	await tap(KEY_M);await tap(KEY_ENTER);await tap(KEY_RIGHT);await tap(KEY_ENTER)
	assert(desk.get_node("MaskPreview").visible and desk.get_node("MaskPreview")._applied)
	await tap(KEY_V);await tap(KEY_M)
	assert(desk._mask_applies(rows[0]) and not desk._mask_applies(rows[1]))
	await tap(KEY_RIGHT)
	assert(desk._photo==1 and desk._visible_pixels==raw and desk.get_node("Image").texture==texture)
	assert(desk._visible_pixels.get_data()==a.get_data() and not desk._mask_applies(rows[1]))
	assert(desk.selected_photo_ids().size()==3)
	await tap(KEY_K)
	var tiles:Control=desk.get_node("InputTray/Tiles")
	var tile0:Texture2D=tiles.get_child(0).get_node("Image").texture
	var tile1:Texture2D=tiles.get_child(1).get_node("Image").texture
	var tile2:Texture2D=tiles.get_child(2).get_node("Image").texture
	assert(tile0.get_image().get_data()!=tile1.get_image().get_data())
	var expected:=a.duplicate() as Image
	expected.resize(320,180,Image.INTERPOLATE_BILINEAR)
	assert(tile1.get_image().get_data()==expected.get_data())
	assert(tile2.get_image().get_data()!=expected.get_data())
	await tap(KEY_ESCAPE)
	assert(desk._visible_pixels.get_data()==a.get_data())
	await tap(KEY_S)
	assert(desk.selected_photo_ids()==[rows[0].metadata.capture_id,rows[2].metadata.capture_id])
	assert(desk._mask_draft.is_empty())
	await tap(KEY_RIGHT)
	assert(desk._visible_pixels.get_data()==b.get_data() and desk._raw_revisits.size()<=2)
	assert(Store.load_slot(1).records==rows and Store.load_slot(1).digest==stored.digest)
	await tap(KEY_ESCAPE)
	assert(desk._raw_revisits.is_empty() and desk._visible_pixels==null and not desk.visible)
	print("GSA_OTA_HIST01_OFFICE_RETAKE_RAW_SCOPE_PASS 3")
	unload_current_scene();await process_frame;quit()
func key(code:Key,down:bool):
	var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=down;Input.parse_input_event(e);Input.flush_buffered_events()
func tap(code:Key):
	key(code,true);await process_frame;key(code,false);await process_frame
