extends "res://tests/street_cast_review.gd"
## Match the commuter's real skinned bag against the original vertex pigment.
const Human = preload("res://street/street_human.gd")
const Fit = preload("res://tests/street_satchel_check.gd")
const VIEW := Vector2i(960, 540)
const ROUTE := [[KEY_D,600],[KEY_W,90],[0,1300],[KEY_A,150],[KEY_W,280],[0,1300]]
var _raster_diagnostics := 0
var _census := "--census-only" in OS.get_cmdline_user_args()

func _run() -> void:
	var author := Human.new()
	var a := author._commuter_satchel_arrays(true,false)
	var b := author._commuter_satchel_arrays()
	author._body.free()
	author._leg_rig.free()
	author.free()
	var ai: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bi: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	if ai.size()!=420 or bi.size()!=420:
		return _fail("Original 140 triangles required")
	# UV seam can split indexed rows, never positions, normals or skin weights.
	for i in ai.size():
		for ch in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR]:
			if a[ch][ai[i]]!=b[ch][bi[i]]:
				return _fail("Bag original face data changed")
		for j in 4:
			if a[Mesh.ARRAY_BONES][ai[i]*4+j]!=b[Mesh.ARRAY_BONES][bi[i]*4+j] or a[Mesh.ARRAY_WEIGHTS][ai[i]*4+j]!=b[Mesh.ARRAY_WEIGHTS][bi[i]*4+j]:
				return _fail("Bag skin weights changed")
	var image := Human._satchel_clasp_image()
	var changed := 0
	for y in 64:
		for x in 64:
			if image.get_pixel(x,y) != Color.WHITE:
				if x < 43 or x > 53 or y < 10 or y > 43:
					return _fail("Clasp escaped the forward canvas")
				changed += 1
	if changed < 200 or changed > 374:
		return _fail("Clasp texel extent: "+str(changed))
	var stock:=ArrayMesh.new()
	stock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,b)
	var expected:=stock
	print("GSA_OTA_COMMUTER_BAG_CLASP_SCOPE_PASS 140 ",changed)
	root.size=VIEW
	change_scene_to_file("res://Title.tscn"); await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():return _fail("Normal title focus missing")
	_key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
	var walker:=current_scene.get_node("Walker") as CharacterBody3D
	var model:=current_scene.get_node("Pedestrians").get_child(1).get_node("StreetHuman") as Node3D
	var bag:=model.find_child("StreetSatchel",true,false) as MeshInstance3D
	var camera:=root.get_camera_3d()
	if bag==null or bag.skin==null or model.outfit_id!="crossbody commuter":return _fail("Live skinned commuter satchel missing")
	var live:=bag.mesh as ArrayMesh
	if live.surface_get_arrays(0)!=expected.surface_get_arrays(0):return _fail("Live satchel differs from stock")
	var live_material := bag.material_override as StandardMaterial3D
	if live_material.albedo_texture == null:
		return _fail("No clasp texture on live bag")
	var old_material := live_material.duplicate() as StandardMaterial3D
	old_material.albedo_texture = null
	var found:={}
	var tick:=0
	RenderingServer.render_loop_enabled=false
	for leg:Array in ROUTE:
		if leg[0]!=0:_key(leg[0],true)
		for n in int(leg[1]):
			await physics_frame
			tick+=1
			var feet:Vector3=model.to_global(Vector3(0,.04,0))
			var head:Vector3=model.to_global(Vector3(0,1.72,0))
			var depth:=-(camera.global_transform.affine_inverse()*feet).z
			var incidence:float=(-model.global_basis.z.normalized()).dot(feet.direction_to(camera.global_position))
			if depth<2.0 or depth>6.5 or incidence<.4 or not walker.is_on_floor() or not _readable(walker,camera,feet,head,depth):continue
			if incidence>=.72 and incidence<.80:continue
			var mode:="front" if incidence>=.8 else "oblique"
			if found.has(mode):continue
			var points:=Fit._triangles(bag)
			var rect:=Rect2(camera.unproject_position(points[0]),Vector2.ZERO)
			for q in points:rect=rect.expand(camera.unproject_position(q))
			if not root.get_visible_rect().grow(-8).encloses(rect) or rect.size.x<12 or rect.size.y<9:continue
			if _census or _draw_compare(bag,live,stock,live_material,old_material,Rect2i(rect.grow(4)),mode,tick):
				found[mode]=[tick,depth,incidence,str(rect)]
			if found.size()==2:break
		if leg[0]!=0:_key(leg[0],false)
		if found.size()==2:break
	bag.mesh=live
	RenderingServer.render_loop_enabled=true
	print("GSA_OTA_COMMUTER_BAG_CLASP_FRAMING ",JSON.stringify(found))
	var cleaned := await _finish_mix()
	unload_current_scene()
	for i in 4:await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
		await process_frame
	if not cleaned:
		return _fail("Footstep playback did not drain before scene exit")
	if found.size()!=2:return _fail("Two normal gameplay views of the satchel required")
	print("GSA_OTA_COMMUTER_BAG_CLASP_FRAMING_PASS 2" if _census else "GSA_OTA_COMMUTER_BAG_CLASP_NATIVE_PASS 2")
	quit.call_deferred(0)

func _finish_mix() -> bool:
	var walker := current_scene.get_node("Walker")
	var audio := walker._footsteps as AudioStreamPlayer3D
	if audio == null and not _census:
		return false
	var deadline := Time.get_ticks_msec() + 800
	while audio != null and audio.playing and Time.get_ticks_msec() < deadline:
		OS.delay_msec(4)
		await process_frame
	if audio != null and audio.playing:
		return false
	var until := Time.get_ticks_msec() + maxi(40, ceili(AudioServer.get_output_latency() * 2000.0))
	while Time.get_ticks_msec() < until:
		OS.delay_msec(4)
		await process_frame
	return true


func _draw_compare(cap: MeshInstance3D, live: ArrayMesh, stock: ArrayMesh, candidate: Material, original: Material,
		crop: Rect2i, label: String, tick: int) -> bool:
	cap.mesh = stock
	cap.material_override = original
	var a := _pixels()
	cap.mesh = live
	cap.material_override = candidate
	var b := _pixels()
	cap.mesh = stock
	cap.material_override = original
	var aa := _pixels()
	cap.mesh = live
	cap.material_override = candidate
	if a.is_empty() or a.size() != b.size() or a != aa:
		if _raster_diagnostics < 12:
			_raster_diagnostics += 1
			print("GSA_OTA_COMMUTER_BAG_CLASP_REPEAT ", JSON.stringify([tick, label, a.size(), b.size(), a == aa]))
		return false
	var count := 0
	var outside := 0
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var off := i * channels
		var delta := maxi(absi(a[off] - b[off]), maxi(absi(a[off + 1] - b[off + 1]), absi(a[off + 2] - b[off + 2])))
		if delta > 0 and not crop.has_point(Vector2i(i % VIEW.x, i / VIEW.x)):
			outside += 1
		if delta >= 4:
			count += 1
	if _raster_diagnostics < 12:
		_raster_diagnostics += 1
		print("GSA_OTA_COMMUTER_BAG_CLASP_COMPARE ", JSON.stringify([tick, label, count, outside, str(crop)]))
	if outside > 0:
		printerr("Satchel clasp changed unrelated pixels: ", outside)
		return false
	if count < 18:
		return false
	var save_to := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format := Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8
		for pair in [["before", a], ["after", b]]:
			var image := Image.create_from_data(VIEW.x, VIEW.y, false, format, pair[1])
			var path: String = save_to.path_join("commuter-bag-clasp-" + label + "-" + pair[0] + ".png")
			if image.save_png(path) != OK:
				printerr("Could not preserve commuter-satchel-crease evidence ", path)
				return false
	print("GSA_OTA_COMMUTER_BAG_CLASP_RASTER ", JSON.stringify([tick, label, count, outside]))
	return true


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()


