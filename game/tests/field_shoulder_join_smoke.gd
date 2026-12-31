extends SceneTree
const Human=preload("res://street/street_human.gd")
const SIZE := Vector2i(960,540)
var geometry_only := "--geometry-only" in OS.get_cmdline_user_args()
const ROUTE := [[KEY_D,82],[KEY_W,408],[KEY_S,396],[KEY_D,432],[KEY_W,476]]
func _initialize():
	run.call_deferred()
func key(code:int,pressed:bool):
	var e:=InputEventKey.new()
	e.keycode=code;e.physical_keycode=code;e.pressed=pressed;Input.parse_input_event(e);Input.flush_buffered_events()
func run():
	root.size=SIZE
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	assert(current_scene.get_node("Center/Content/Street").has_focus())
	key(KEY_ENTER,true);await process_frame;key(KEY_ENTER,false)
	await scene_changed
	var walker:=current_scene.get_node("Walker") as CharacterBody3D
	var model=walker._avatar
	var sleeves: Array[MeshInstance3D]=[]
	for part in model.find_children("Sleeve","MeshInstance3D",true,false):sleeves.append(part as MeshInstance3D)
	assert(sleeves.size()==2)
	var original: Array[ArrayMesh] = []
	var rendered: Array[ArrayMesh] = []
	var stock: Array = Human._sleeve_samples[Vector4i(0,1,0,0)]
	for side_i in 2:
		var side := -1.0 if side_i == 0 else 1.0
		var part:=sleeves[side_i]
		var a:=ArrayMesh.new()
		a.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,stock)
		var patch:=Human._field_shoulder_join(stock,side)
		var b:=ArrayMesh.new()
		b.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,patch)
		assert(var_to_bytes(part.mesh.surface_get_arrays(0))==var_to_bytes(b.surface_get_arrays(0)))
		assert(a.get_surface_count()==b.get_surface_count())
		var changed:=0
		for attr in [Mesh.ARRAY_INDEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
			assert(var_to_bytes(stock[attr])==var_to_bytes(patch[attr]))
		for i in stock[Mesh.ARRAY_VERTEX].size():
			var v:Vector3=stock[Mesh.ARRAY_VERTEX][i]
			var w:Vector3=patch[Mesh.ARRAY_VERTEX][i]
			if v==w:
				assert(stock[Mesh.ARRAY_NORMAL][i]==patch[Mesh.ARRAY_NORMAL][i])
				continue
			changed+=1
			assert(v.y>-.13 and side*v.x<0.0 and w.y==v.y and w.z==v.z)
			assert(side*(w.x-v.x)<0.0 and absf(w.x-v.x)<=.02401)
			assert(absf(patch[Mesh.ARRAY_NORMAL][i].length()-1.0)<.0001)
		assert(changed>=12)
		original.append(a)
		rendered.append(part.mesh)
	print("GSA_OTA_FIELD_SHOULDER_JOIN_SCOPE_PASS 2")
	if geometry_only:
		unload_current_scene()
		for i in 4: await process_frame
		quit()
		return
	var framing_only := "--framing-only" in OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	var cam:=root.get_camera_3d()
	var sun:=Vector3.ZERO
	for node in current_scene.get_children():
		if node is DirectionalLight3D and node.shadow_enabled:
			sun=node.global_basis.z;break
	assert(sun!=Vector3.ZERO)
	var hits:Dictionary={}
	var tick:=0
	for segment in ROUTE:
		key(segment[0],true)
		for frame in segment[1]:
			await physics_frame
			tick+=1
			if tick%9!=0 or not walker.is_on_floor():continue
			var back:Vector3=model._body.global_basis.z.normalized()
			var at:Vector3=model._body.to_global(Vector3(0,1.28,.12))
			var depth:=-(cam.global_transform.affine_inverse()*at).z
			if depth<3 or depth>7 or back.dot(at.direction_to(cam.global_position))<.6 or sun.dot(back)<.16:continue
			var query:=PhysicsRayQueryParameters3D.create(at,at+sun*42);query.exclude=[walker.get_rid()]
			var label:="sun" if walker.get_world_3d().direct_space_state.intersect_ray(query).is_empty() else "shade"
			if hits.has(label):continue
			var bounds:Array=[]
			for part in sleeves:
				var rect:=Rect2()
				for x:float in [-.09,.09]:
					for y:float in [-.16,.065]:
						for z:float in [-.10,.10]:
							var px:=cam.unproject_position(part.to_global(Vector3(x,y,z)))
							rect=Rect2(px,Vector2.ONE) if rect==Rect2() else rect.expand(px)
				if rect.size.x<5 or rect.size.y<5 or not root.get_visible_rect().grow(-8).encloses(rect):break
				bounds.append(rect)
			if bounds.size()!=2:continue
			if not framing_only and not compare(sleeves, original, rendered, bounds, label, tick):
				continue
			hits[label]=true
			print("GSA_OTA_FIELD_SHOULDER_JOIN_VIEW ",label," ",tick," ",depth," ",bounds)
			if hits.size()==2:break
		key(segment[0],false)
		if hits.size()==2:break
	assert(hits.size()==2)
	# Normal exit and bounded wall-clock retirement of any native playback
	# references, without affecting the already captured walking frames.
	var playbacks: Array[WeakRef] = []
	for child in current_scene.get_node("VehicleAudio").get_children():
		if child is AudioStreamPlayer and child.playing:
			var playback: AudioStreamPlayback = child.get_stream_playback()
			if playback != null:
				playbacks.append(weakref(playback))
	var street_id:=current_scene.get_instance_id()
	original.clear()
	rendered.clear()
	RenderingServer.render_loop_enabled = true
	key(KEY_ESCAPE,true)
	await scene_changed
	key(KEY_ESCAPE,false)
	assert(current_scene!=null and current_scene.scene_file_path=="res://Title.tscn")
	for i in 4:await process_frame
	assert(not is_instance_id_valid(street_id))
	if not framing_only:
		await RenderingServer.frame_post_draw
		var quiet_until:=Time.get_ticks_msec()+300
		while Time.get_ticks_msec()<quiet_until:
			await process_frame
	var deadline:=Time.get_ticks_msec()+2000
	while remaining_playbacks(playbacks)>0 and Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	assert(remaining_playbacks(playbacks)==0)
	print("GSA_OTA_FIELD_SHOULDER_JOIN_AUDIO_DRAIN_PASS ",playbacks.size())
	print("GSA_OTA_FIELD_SHOULDER_JOIN_NORMAL_EXIT_PASS")
	print("GSA_OTA_FIELD_SHOULDER_JOIN_FRAMING_PASS 2" if framing_only else "GSA_OTA_FIELD_SHOULDER_JOIN_NATIVE_PASS 2")
	quit.call_deferred()

func remaining_playbacks(playbacks:Array[WeakRef])->int:
	var count:=0
	for playback in playbacks:
		if playback.get_ref()!=null:count+=1
	return count

func pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var frame := root.get_texture().get_image()
	return frame.get_data() if frame != null and frame.get_size() == SIZE else PackedByteArray()

func compare(sleeves: Array[MeshInstance3D], original: Array[ArrayMesh], rendered: Array[ArrayMesh], bounds: Array, label: String, tick: int) -> bool:
	for i in sleeves.size(): sleeves[i].mesh = original[i]
	var a := pixels()
	for i in sleeves.size(): sleeves[i].mesh = rendered[i]
	var b := pixels()
	for i in sleeves.size(): sleeves[i].mesh = original[i]
	var aa := pixels()
	for i in sleeves.size(): sleeves[i].mesh = rendered[i]
	if a.is_empty() or a.size() != b.size() or a != aa:
		return false
	var channels := a.size() / (SIZE.x * SIZE.y)
	var count := 0
	var outside := 0
	for i in SIZE.x * SIZE.y:
		var off := i * channels
		var delta := maxi(absi(a[off] - b[off]), maxi(absi(a[off + 1] - b[off + 1]), absi(a[off + 2] - b[off + 2])))
		if delta == 0: continue
		var pt := Vector2i(i % SIZE.x, i / SIZE.x)
		if not Rect2i(bounds[0].grow(8)).has_point(pt) and not Rect2i(bounds[1].grow(8)).has_point(pt):
			outside += 1
		if delta >= 4: count += 1
	if outside > 0 or count < 8:
		print("GSA_OTA_FIELD_SHOULDER_JOIN_RETRY ", label," ",tick," ",count," ",outside)
		return false
	var save_to := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format := Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8
		for pair in [["before", a], ["after", b]]:
			var frame := Image.create_from_data(SIZE.x, SIZE.y, false, format, pair[1])
			if frame.save_png(save_to.path_join("field-shoulder-join-" + label + "-" + pair[0] + ".png")) != OK:
				return false
	print("GSA_OTA_FIELD_SHOULDER_JOIN_RASTER ", label," ",tick," ",count," ",outside)
	return true
