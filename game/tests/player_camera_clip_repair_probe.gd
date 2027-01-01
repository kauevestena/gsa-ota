extends SceneTree
const VIEW:=Vector2i(960,540)
var _native:=DisplayServer.get_name()!="headless"
var _output:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
const ROUTE := [[KEY_D,445],[KEY_W,560],[KEY_A,80],[KEY_S,80],[KEY_NONE,1500],[KEY_W,120],[KEY_NONE,40]]
func _initialize()->void:
	run.call_deferred()
func key(k:Key,v:bool):
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=v;Input.parse_input_event(e);Input.flush_buffered_events()
func run()->void:
	root.size=VIEW
	change_scene_to_file("res://Title.tscn");await scene_changed
	key(KEY_ENTER,true);await process_frame;key(KEY_ENTER,false);await scene_changed
	var w:Node3D=current_scene.get_node("Walker")
	var c:=root.get_camera_3d()
	var tick:=0
	var close:=0
	var hidden:=0
	var restored:=0
	var last:=false
	var at:=INF
	var rows=[]
	var compared:=0
	var clear_witness:=0
	RenderingServer.render_loop_enabled=false
	for leg in ROUTE:
		if leg[0]!=KEY_NONE:key(leg[0],true)
		for j in leg[1]:
			await physics_frame;tick+=1
			var focus:=w.global_position+Vector3.UP*.50
			var dist:=c.global_position.distance_to(focus)
			at=minf(at,dist)
			if dist<.85:close+=1
			var h:bool=not w._avatar.visible
			hidden+=int(h)
			restored+=int(last and not h)
			last=h
			if dist<.85 and not h:push_error("Near view exposes body geometry");quit(1);return
			if dist>=1.05 and h:push_error("Clear view did not restore surveyor");quit(1);return
			if tick==1502 or tick==1563:
				rows.append([tick,dist,str(w.global_position),str(c.global_position)])
				if not h:return _fail("Expected wall-compressed view")
				if _native and not _compare(w,c,str(tick)):return _fail("Near camera comparison failed")
				compared+=1
			if tick==2825:
				if h or dist<1.05:return _fail("Expected restored third-person view")
				clear_witness+=1
				if _native:
					var a:=_pixels()
					w._avatar.visible=true
					var b:=_pixels()
					if a.is_empty() or a!=b:return _fail("Clear camera frame changed")
					_save("clear-restored",b)
		if leg[0]!=KEY_NONE:key(leg[0],false)
	RenderingServer.render_loop_enabled=true
	if hidden==0 or restored==0 or compared!=2 or clear_witness!=1:return _fail("Missing near/clear witnesses")
	print("GSA_OTA_PLAYER_CAMERA_CLIP_SCOPE_PASS ",tick," ",close," ",hidden," ",restored)
	# Retain only weak references to mixer playbacks before any stop/scene
	# transition. A fixed-fps replay can outrun the native audio thread.
	var playbacks:Array[WeakRef]=[]
	if _native:
		for kind in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
			for audio in current_scene.find_children("*",kind,true,false):
				if audio.playing:
					var playback:AudioStreamPlayback=audio.get_stream_playback()
					if playback!=null:playbacks.append(weakref(playback))
	# Check the actual presentation ownership API after the route. It
	# must not leave the walker hidden on a normal disembarkation.
	w.set_riding(true)
	if w.visible or w.collision_layer!=0 or not w._avatar.visible or w._camera_body_hidden:
		return _fail("Riding retained near-camera state")
	w.set_riding(false)
	if not w.visible or not w._avatar.visible or w.collision_layer!=1 or w._camera_body_hidden:
		return _fail("Disembarkation retained hidden visual state")
	print("GSA_OTA_PLAYER_CAMERA_CLIP_RIDING_RESET_PASS")
	if _native and w._footsteps!=null:
		var deadline:=Time.get_ticks_msec()+800
		while w._footsteps.playing and Time.get_ticks_msec()<deadline:
			OS.delay_msec(4);await process_frame
		if w._footsteps.playing:return _fail("Walking audio did not retire")
	var street_id:=current_scene.get_instance_id()
	w=null
	c=null
	key(KEY_ESCAPE,true);await scene_changed;key(KEY_ESCAPE,false)
	for i in 4:await process_frame
	if is_instance_id_valid(street_id) or current_scene.scene_file_path!="res://Title.tscn":return _fail("Street did not retire")
	if _native:
		# Let the mix thread and renderer retire the old resources before
		# quitting. Do not skip native raster or audio checks on a timeout.
		await RenderingServer.frame_post_draw
		var deadline:=Time.get_ticks_msec()+2000
		var drain_until:=Time.get_ticks_msec()+120
		while (playbacks.any(func(ref):return ref.get_ref()!=null) or Time.get_ticks_msec()<drain_until) and Time.get_ticks_msec()<deadline:
			OS.delay_msec(10);await process_frame
		if playbacks.any(func(ref):return ref.get_ref()!=null):return _fail("Camera clip scene audio did not retire")
		print("GSA_OTA_PLAYER_CAMERA_CLIP_AUDIO_DRAIN_PASS")
	print("GSA_OTA_PLAYER_CAMERA_CLIP_NORMAL_EXIT_PASS")
	if _native:print("GSA_OTA_PLAYER_CAMERA_CLIP_NATIVE_PASS 2 1")
	quit.call_deferred()
func _pixels()->PackedByteArray:
	RenderingServer.force_draw(true,0.0)
	var im:=root.get_texture().get_image()
	return im.get_data() if im!=null and im.get_size()==VIEW else PackedByteArray()
func _save(name:String,data:PackedByteArray)->void:
	if _output.is_empty():return
	var format:=Image.FORMAT_RGBA8 if data.size()==4*VIEW.x*VIEW.y else Image.FORMAT_RGB8
	assert(Image.create_from_data(VIEW.x,VIEW.y,false,format,data).save_png(_output.path_join("player-camera-clip-"+name+".png"))==OK)
func _compare(w:Node3D,c:Camera3D,name:String)->bool:
	var pose:=w.global_transform;var camera:=c.global_transform;var layer:int=w.collision_layer
	w._avatar.visible=true
	var a:=_pixels()
	w._avatar.visible=false
	var b:=_pixels()
	w._avatar.visible=true
	var again:=_pixels()
	w._avatar.visible=false
	if a.is_empty() or a==b or a!=again or w.global_transform!=pose or c.global_transform!=camera or w.collision_layer!=layer:return false
	var channels:=a.size()/(VIEW.x*VIEW.y)
	var changed:=0
	for i in VIEW.x*VIEW.y:
		var n:=i*channels
		if maxi(absi(a[n]-b[n]),maxi(absi(a[n+1]-b[n+1]),absi(a[n+2]-b[n+2])))>=4:changed+=1
	if changed<10000:return false
	print("GSA_OTA_PLAYER_CAMERA_CLIP_RASTER ",name," ",changed)
	_save(name+"-before",a);_save(name+"-after",b)
	return true
func _fail(reason:String)->void:
	push_error(reason);quit(1)
