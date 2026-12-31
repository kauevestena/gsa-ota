extends "res://tests/survey_rear_art_smoke.gd"
## Original front reflector pigment; actual R reverse-look camera after boarding.
const VIEW := Vector2i(960,540)
var _census := "--census-only" in OS.get_cmdline_user_args()

func _run() -> void:
	root.size=VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus(): return _fail("Street focus")
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var car:=current_scene.get_node("SurveyCar") as SurveyCar
	var shell:=car.get_node("SurveyFrontFascia") as MeshInstance3D
	var live:=shell.mesh as ArrayMesh
	var author:=SurveyCar.new()
	author._build_front_fascia(Color(Color(car.body_paint).lightened(.15).to_html(false)),false)
	var stock:=author.get_node("SurveyFrontFascia").mesh as ArrayMesh
	author.free()
	var a:=stock.surface_get_arrays(0)
	var b:=live.surface_get_arrays(0)
	var ai: PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var bi: PackedInt32Array=b[Mesh.ARRAY_INDEX]
	if stock.get_aabb()!=live.get_aabb() or bi.size()!=ai.size() or bi.size()!=138: return _fail("Fascia triangle budget or bounds differ")
	var scoped:Array[Vector3]=[]
	var changed:=0
	for i in ai.size():
		for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL]:
			if a[attr][ai[i]]!=b[attr][bi[i]]:return _fail("Original fascia geometry altered")
		if a[Mesh.ARRAY_COLOR][ai[i]]==b[Mesh.ARRAY_COLOR][bi[i]]:continue
		var p:Vector3=b[Mesh.ARRAY_VERTEX][bi[i]]
		if absf(p.x)<.4179 or absf(p.x)>.6741 or absf(p.y-.014)>.0001 or absf(p.z+1.945)>.0001:
			return _fail("Pigment escapes reflector lower edge")
		changed+=1
	for side:float in [-1.0,1.0]:
		for x:float in [.418,.674]:
			scoped.append(Vector3(side*x,.014,-1.945))
			scoped.append(Vector3(side*x,.156,-1.894))
	if changed!=6:return _fail("Unexpected reflector corner count")
	print("GSA_OTA_SURVEY_FRONT_LENS_SCOPE_PASS 6")
	_key(KEY_E,true)
	await _wait(2)
	_key(KEY_E,false)
	if not await BoardingWait.until_seated(self,car): return _fail("Could not board")
	await _wait(35)
	_key(KEY_R,true)
	await _wait(15)
	RenderingServer.render_loop_enabled=false
	var camera:=root.get_camera_3d()
	var parked:=_compare(shell,live,stock,camera,scoped,"parked")
	_key(KEY_S,true)
	_key(KEY_A,true)
	await _wait(40)
	_key(KEY_S,false)
	_key(KEY_A,false)
	await _wait(10)
	var reversing:=_compare(shell,live,stock,camera,scoped,"turn")
	_key(KEY_R,false)
	RenderingServer.render_loop_enabled=true
	if not parked or not reversing: return _fail("Need two readable normal reverse-look frames")
	var playback_refs:Array[WeakRef]=[]
	for child in current_scene.get_node("VehicleAudio").get_children():
		if child is AudioStreamPlayer and child.playing:
			var playback: AudioStreamPlayback=child.get_stream_playback()
			if playback!=null:playback_refs.append(weakref(playback))
	if not _census and playback_refs.size()!=3:return _fail("Normal vehicle audio not active")
	# Return via the normal Title transition and release test-owned
	# mesh/scene references before the renderer and mixer retire them.
	var street_id:=current_scene.get_instance_id()
	car=null
	shell=null
	live=null
	stock=null
	camera=null
	a.clear()
	b.clear()
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(street_id) or current_scene.scene_file_path!="res://Title.tscn":
		return _fail("Front lens Street failed to retire")
	var deadline:=Time.get_ticks_msec()+2000
	while playback_refs.any(func(ref):return ref.get_ref()!=null) and Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	if playback_refs.any(func(ref):return ref.get_ref()!=null):return _fail("Vehicle audio teardown incomplete")
	print("GSA_OTA_SURVEY_FRONT_LENS_FRAMING_PASS 2" if _census else "GSA_OTA_SURVEY_FRONT_LENS_NATIVE_PASS 2")
	print("GSA_OTA_SURVEY_FRONT_LENS_NORMAL_EXIT_PASS")
	quit.call_deferred()

func _compare(mesh: MeshInstance3D,live:ArrayMesh,stock:ArrayMesh,camera:Camera3D,scoped:Array[Vector3],label:String)->bool:
	var rect:=Rect2(camera.unproject_position(mesh.to_global(scoped[0])),Vector2.ZERO)
	for p in scoped:rect=rect.expand(camera.unproject_position(mesh.to_global(p)))
	print("GSA_OTA_SURVEY_FRONT_LENS_FRAME ",label," ",rect)
	if rect.size.x<25 or rect.size.y<4 or not root.get_visible_rect().grow(-10).encloses(rect): return false
	if _census:return true
	mesh.mesh=stock
	var a:=_pixels()
	mesh.mesh=live
	var b:=_pixels()
	mesh.mesh=stock
	var aa:=_pixels()
	mesh.mesh=live
	if a.is_empty() or a.size()!=b.size() or a!=aa:return false
	var crop:=Rect2i(rect.grow(4))
	var count:=0
	var outside:=0
	var channels:=a.size()/(VIEW.x*VIEW.y)
	for i in VIEW.x*VIEW.y:
		var off:=i*channels
		var delta:=maxi(absi(a[off]-b[off]),maxi(absi(a[off+1]-b[off+1]),absi(a[off+2]-b[off+2])))
		if delta>0 and not crop.has_point(Vector2i(i%VIEW.x,i/VIEW.x)):outside+=1
		if delta>=4:count+=1
	print("GSA_OTA_SURVEY_FRONT_LENS_RASTER ",label," ",count," ",outside)
	if count<10 or outside>0 or _output.is_empty():return false
	for pair in [["before",a],["after",b]]:
		var img:=Image.create_from_data(VIEW.x,VIEW.y,false,Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8,pair[1])
		if img.save_png(_output.path_join("survey-front-lens-"+label+"-"+pair[0]+".png"))!=OK:return false
	return true

func _pixels()->PackedByteArray:
	RenderingServer.force_draw(true,0.0)
	var im:=root.get_texture().get_image()
	return im.get_data() if im!=null and im.get_size()==VIEW else PackedByteArray()
