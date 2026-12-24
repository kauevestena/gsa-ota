extends "res://tests/drive_loop_smoke.gd"
## Compare original parked cargo-van lenses through the ordinary keyboard-driven chase camera.
const Van=preload("res://street/street_depot_panelvan.gd")
const VIEW:=Vector2i(960,540)
class Stock extends "res://street/street_depot_panelvan.gd":
	func _rear_lens_tone(side:float)->void:
		_rear_door_strip(side*0.605,side*0.704,0.272,0.465,Color("#a84132"))
		_rear_door_strip(side*0.605,side*0.704,0.472,0.523,Color("#be8a4f"))

var _before:ArrayMesh
var _after:ArrayMesh
var _views:Dictionary={}
var _attempts:Dictionary={}
var _framing:bool="--framing-only" in OS.get_cmdline_user_args()
var _capture:String=OS.get_environment("GSA_OTA_STREET_CAPTURE")

func _run()->void:
	root.size=VIEW
	if not _framing and DisplayServer.get_name()=="headless":
		_fail("Need native rear-lens views");return
	Van._van_samples=[]
	var stock:StaticBody3D=Stock.new().make_van()
	var stock_shell:MeshInstance3D=stock.get_node("PanelVanBody")
	_before=stock_shell.mesh
	var old_transform:Transform3D=stock.get_child(1).transform
	var old_shape:Vector3=stock.get_child(1).shape.size
	var old_atlas:Texture2D=stock_shell.material_override.albedo_texture
	stock.free()
	Van._van_samples=[]
	change_scene_to_file("res://Title.tscn");await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		_fail("Street lost keyboard focus");return
	_key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
	var van:StaticBody3D=current_scene.get_node("DepotPanelVan")
	var shell:MeshInstance3D=van.get_node("PanelVanBody")
	_after=shell.mesh
	if old_transform!=van.get_child(1).transform or old_shape!=van.get_child(1).shape.size or old_atlas!=shell.material_override.albedo_texture or not _scope():
		_fail("Rear-lens colors changed the original van, atlas or collider");return
	print("GSA_OTA_VAN_REAR_LENSES_SCOPE_PASS 24")
	var car:SurveyCar=current_scene.get_node("SurveyCar")
	_key(KEY_E,true)
	for i in 4:await physics_frame
	_key(KEY_E,false)
	if not await BoardingWait.until_seated(self,car):_fail("Could not board");return
	for i in 7:
		if not await _drive_toward(car,ROUTE[i]):_fail("Original road loop missed");return
	var camera:=root.get_camera_3d()
	RenderingServer.render_loop_enabled=false
	var sample:=func():_sample(car,van,shell,camera)
	physics_frame.connect(sample)
	var reached:=await _drive_toward(car,ROUTE[7])
	physics_frame.disconnect(sample)
	for k:Key in [KEY_W,KEY_A,KEY_D,KEY_SPACE]:_key(k,false)
	shell.mesh=_after
	RenderingServer.render_loop_enabled=true
	if not reached or _views.size()!=2:
		_fail("Need both ordinary chase-camera rear-lens views: "+str(_views));return
	# Collect only weak references to the existing live audio streams.
	# Fixed-FPS driving can otherwise quit before the real audio mixer
	# releases the playback objects (same guard as the cargo witness).
	var playbacks: Array[WeakRef] = []
	for child in current_scene.get_node("VehicleAudio").get_children():
		if child is AudioStreamPlayer and child.playing:
			var playback: AudioStreamPlayback = child.get_stream_playback()
			if playback != null:
				playbacks.append(weakref(playback))
	if not _framing and playbacks.size() != 3:
		return _fail("Expected the three ordinary vehicle audio playbacks")
	# The comparison is complete; stop and leave using ordinary controls.
	sample = Callable()
	_before = null
	_after = null
	old_atlas = null
	_key(KEY_SPACE,true)
	for i in 85:await physics_frame
	_key(KEY_SPACE,false)
	if absf(car.speed)>0.1:return _fail("Survey car did not stop before leaving")
	var street_id:=current_scene.get_instance_id()
	_key(KEY_ESCAPE,true)
	await scene_changed
	_key(KEY_ESCAPE,false)
	if current_scene==null or current_scene.scene_file_path!="res://Title.tscn":
		return _fail("Normal exit did not return to Title")
	for i in 4:await process_frame
	if is_instance_id_valid(street_id):return _fail("Street scene survived normal exit")
	var deadline:=Time.get_ticks_msec()+2000
	while _remaining_playbacks(playbacks)>0 and Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	if _remaining_playbacks(playbacks)!=0:return _fail("Vehicle playback references survived the bounded audio drain")
	print("GSA_OTA_VAN_REAR_LENSES_AUDIO_DRAIN_PASS ",playbacks.size())
	print("GSA_OTA_VAN_REAR_LENSES_FRAMING_PASS 2" if _framing else "GSA_OTA_VAN_REAR_LENSES_NATIVE_PASS 2")
	quit.call_deferred()

func _remaining_playbacks(playbacks:Array[WeakRef])->int:
	var n:=0
	for playback in playbacks:
		if playback.get_ref()!=null:n+=1
	return n

func _scope()->bool:
	if _before.get_aabb()!=_after.get_aabb() or _before.get_faces()!=_after.get_faces():return false
	var a:Array=_before.surface_get_arrays(0);var b:Array=_after.surface_get_arrays(0)
	var ai:PackedInt32Array=a[Mesh.ARRAY_INDEX];var bi:PackedInt32Array=b[Mesh.ARRAY_INDEX]
	if ai.size()!=bi.size():return false
	var changed:=0
	for i in ai.size():
		for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
			if a[attr][ai[i]]!=b[attr][bi[i]]:return false
		if a[Mesh.ARRAY_COLOR][ai[i]]==b[Mesh.ARRAY_COLOR][bi[i]]:continue
		var p:Vector3=b[Mesh.ARRAY_VERTEX][bi[i]]
		if absf(p.x)<.604 or absf(p.x)>.705 or p.y<.271 or p.y>.524 or p.z<=1.85:return false
		changed+=1
	return changed==24

func _sample(car:SurveyCar,van:StaticBody3D,shell:MeshInstance3D,camera:Camera3D)->void:
	if root.get_camera_3d()!=camera:return
	var hit:=van.to_global(Vector3(-.65,.39,1.875))
	var out:=van.global_basis.z.normalized()
	var depth:=-(camera.global_transform.affine_inverse()*hit).z
	var incidence:=out.dot(hit.direction_to(camera.global_position))
	if depth<2.75 or depth>7.0 or incidence<.25 or camera.is_position_behind(hit):return
	var key:="far" if depth>5.0 else "near"
	if _views.has(key):return
	var bounds:Array[Rect2i]=[]
	var near:=Rect2()
	for side:float in [-1.0,1.0]:
		var r:=Rect2(camera.unproject_position(van.to_global(Vector3(side*.65,.39,1.875))),Vector2.ZERO)
		for x:float in [.605,.704]:
			for y:float in [.272,.523]:
				r=r.expand(camera.unproject_position(van.to_global(Vector3(side*x,y,1.875))))
		bounds.append(Rect2i(r.grow(3)))
		if side<0:near=r
	if not Rect2(Vector2.ZERO,Vector2(VIEW)).grow(-15).encloses(near) or near.size.x<7 or near.size.y<13:return
	var q:=PhysicsRayQueryParameters3D.create(hit+out*.02,camera.global_position)
	q.exclude=[car.get_rid(),van.get_rid()]
	if not car.get_world_3d().direct_space_state.intersect_ray(q).is_empty():return
	if not _framing:
		if int(_attempts.get(key,0))>=10:return
		_attempts[key]=int(_attempts.get(key,0))+1
		shell.mesh=_before
		var a:=_pixels()
		shell.mesh=_after
		var b:=_pixels()
		shell.mesh=_before
		var aa:=_pixels()
		shell.mesh=_after
		if a.is_empty() or a.size()!=b.size() or a!=aa:return
		var changed:=0;var outside:=0
		var channels:=a.size()/(VIEW.x*VIEW.y)
		for i in VIEW.x*VIEW.y:
			var k:=i*channels
			var delta:=maxi(absi(a[k]-b[k]),maxi(absi(a[k+1]-b[k+1]),absi(a[k+2]-b[k+2])))
			var pos:=Vector2i(i%VIEW.x,i/VIEW.x)
			if delta>0 and not (bounds[0].has_point(pos) or bounds[1].has_point(pos)):outside+=1
			if delta>=4:changed+=1
		if changed<14 or outside>0:
			print("GSA_OTA_VAN_REAR_LENSES_COMPARE ",key," ",changed," ",outside);return
		if not _capture.is_empty():
			var format:=Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8
			if Image.create_from_data(VIEW.x,VIEW.y,false,format,a).save_png(_capture.path_join("parked-van-lens-"+key+"-before.png"))!=OK or Image.create_from_data(VIEW.x,VIEW.y,false,format,b).save_png(_capture.path_join("parked-van-lens-"+key+"-after.png"))!=OK:return
		print("GSA_OTA_VAN_REAR_LENSES_RASTER ",key," ",changed," ",outside)
	_views[key]=[depth,incidence,str(near)]
	print("GSA_OTA_VAN_REAR_LENSES_VIEW ",key," ",JSON.stringify(_views[key]))

func _pixels()->PackedByteArray:
	RenderingServer.force_draw(true,0.0)
	var image:=root.get_texture().get_image()
	return image.get_data() if image!=null and image.get_size()==VIEW else PackedByteArray()
