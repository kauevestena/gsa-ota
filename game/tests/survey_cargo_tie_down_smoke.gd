extends "res://tests/survey_rear_art_smoke.gd"
## Ordinary boarding and two normal chase-camera views through hatch glass.
const VIEW := Vector2i(960,540)
var _census := "--census-only" in OS.get_cmdline_user_args()

func _run() -> void:
	root.size=VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var car := current_scene.get_node("SurveyCar") as SurveyCar
	var body := car.get_node("SurveyBodyShell") as MeshInstance3D
	var live := body.mesh as ArrayMesh
	var arrays := live.surface_get_arrays(0)
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var stock_indices := PackedInt32Array()
	var scoped: Array[Vector3]=[]
	for i in range(0,indices.size(),3):
		if _is_cargo_tie_down(points[indices[i]],points[indices[i+1]],points[indices[i+2]]):
			for k in 3:scoped.append(points[indices[i+k]])
		else:
			for k in 3:stock_indices.append(indices[i+k])
	if scoped.size()!=60 or stock_indices.size()!=indices.size()-60:
		_fail("Cargo retainer geometry boundary differs")
		return
	# Build the unstrapped control through the original production SurfaceTool
	# path. Re-encoding every already-packed vertex normal in a filtered mesh
	# can perturb unrelated roof/glass pixels by a single code value.
	var stock_car := SurveyCar.new()
	stock_car.body_paint = car.body_paint
	stock_car.wait_for_depot_fleet_finish = true
	stock_car._cargo_tie_downs = false
	current_scene.add_child(stock_car)
	var stock := stock_car.get_node("SurveyBodyShell").mesh as ArrayMesh
	stock_car.free()
	if stock.get_aabb() != live.get_aabb():
		_fail("Unstrapped case changed the body envelope")
		return
	var original := stock.surface_get_arrays(0)
	var original_indices: PackedInt32Array = original[Mesh.ARRAY_INDEX]
	if original_indices.size() != stock_indices.size():
		_fail("Unstrapped body triangle count differs")
		return
	for i in original_indices.size():
		for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR]:
			if original[attr][original_indices[i]] != arrays[attr][stock_indices[i]]:
				_fail("Original body face attribute differs")
				return
	if live.shadow_mesh != null:
		if stock.shadow_mesh == null:
			_fail("Original body shadow proxy missing")
			return
		var shadow_arr := live.shadow_mesh.surface_get_arrays(0)
		var shadow_v: PackedVector3Array = shadow_arr[Mesh.ARRAY_VERTEX]
		var shadow_i: PackedInt32Array = shadow_arr[Mesh.ARRAY_INDEX]
		var shadow_keep := PackedInt32Array()
		for i in range(0, shadow_i.size(), 3):
			if not _is_cargo_tie_down(shadow_v[shadow_i[i]], shadow_v[shadow_i[i+1]], shadow_v[shadow_i[i+2]]):
				for k in 3: shadow_keep.append(shadow_i[i+k])
		var prior := stock.shadow_mesh.surface_get_arrays(0)
		var prior_i: PackedInt32Array = prior[Mesh.ARRAY_INDEX]
		if shadow_i.size()-shadow_keep.size()!=60 or prior_i.size()!=shadow_keep.size():
			_fail("Shadow geometry lost bounded strap faces")
			return
		for i in prior_i.size():
			if prior[Mesh.ARRAY_VERTEX][prior_i[i]] != shadow_v[shadow_keep[i]]:
				_fail("Original shadow face differs")
				return
	print("GSA_OTA_SURVEY_CARGO_ORIGINAL_BODY_CONTROL_PASS")
	print("GSA_OTA_SURVEY_CARGO_TIE_DOWN_SCOPE_PASS 20")
	_key(KEY_E,true)
	await _wait(2)
	_key(KEY_E,false)
	if not await BoardingWait.until_seated(self,car):
		_fail("Could not enter survey car")
		return
	await _wait(35)
	RenderingServer.render_loop_enabled=false
	var camera:=root.get_camera_3d()
	var parked_ok := _compare(body,live,stock,camera,scoped,"parked")
	_key(KEY_S,true)
	await _wait(18)
	_key(KEY_D,true)
	await _wait(18)
	_key(KEY_S,false)
	_key(KEY_D,false)
	await _wait(12)
	var reverse_ok := _compare(body,live,stock,camera,scoped,"reverse")
	RenderingServer.render_loop_enabled=true
	if not parked_ok or not reverse_ok:
		_fail("Need localized visible cargo strap detail in both ordinary views")
		return
	# End this stand-alone screenshot witness with an orderly scene
	# teardown. The temporary mesh controls and live scene must be
	# released while the rendering and glyph services are still alive.
	# The game's three existing vehicle loops stop on scene exit. A
	# fixed-fps screenshot witness can otherwise quit before the real
	# audio mixer releases its playback references (Godot #76745).
	# Observe weak references only: do not keep a playback alive ourselves.
	var playbacks: Array[WeakRef] = []
	for child in current_scene.get_node("VehicleAudio").get_children():
		if child is AudioStreamPlayer and child.playing:
			var playback: AudioStreamPlayback = child.get_stream_playback()
			if playback != null:
				playbacks.append(weakref(playback))
	if not _census and playbacks.size() != 3:
		_fail("Expected all three ordinary vehicle audio playbacks during the native route.")
		return
	stock = null
	live = null
	unload_current_scene()
	for frame in 4:
		await process_frame
	if current_scene != null:
		_fail("Cargo witness did not release the Street scene.")
		return
	# Permit the real audio thread to finish and pump AudioServer updates;
	# simulated fixed-fps frames alone do not guarantee a mixer cycle.
	var deadline := Time.get_ticks_msec() + 2000
	while _live_playbacks(playbacks) > 0 and Time.get_ticks_msec() < deadline:
		OS.delay_msec(10)
		await process_frame
	if _live_playbacks(playbacks) != 0:
		_fail("Vehicle playback references survived the bounded audio drain.")
		return
	print("GSA_OTA_SURVEY_CARGO_AUDIO_DRAIN_PASS ", playbacks.size())
	print("GSA_OTA_SURVEY_CARGO_TEARDOWN_PASS")
	print("GSA_OTA_SURVEY_CARGO_TIE_DOWN_FRAMING_PASS 2" if _census else "GSA_OTA_SURVEY_CARGO_TIE_DOWN_NATIVE_PASS 2")
	quit()

func _live_playbacks(playbacks: Array[WeakRef]) -> int:
	var remaining := 0
	for playback in playbacks:
		if playback.get_ref() != null:
			remaining += 1
	return remaining


func _compare(body: MeshInstance3D,live: ArrayMesh,stock: ArrayMesh,camera: Camera3D,scoped: Array[Vector3],label: String)->bool:
	var rect:=Rect2(camera.unproject_position(body.to_global(scoped[0])),Vector2.ZERO)
	for p: Vector3 in scoped:rect=rect.expand(camera.unproject_position(body.to_global(p)))
	if rect.size.x<6.0 or rect.size.y<5.0 or not root.get_visible_rect().grow(-8).encloses(rect.grow(3)):
		return _fail("Case is not readable from the ordinary chase camera: "+str(rect))
	print("GSA_OTA_SURVEY_CARGO_TIE_DOWN_FRAMING ",label," ",rect)
	if _census:return true
	body.mesh=stock
	var a:=_image()
	body.mesh=live
	var b:=_image()
	body.mesh=stock
	var aa:=_image()
	body.mesh=live
	if a==null or b==null or aa==null:
		return _fail("Missing normal chase frame")
	var bytes_a:=a.get_data()
	var bytes_b:=b.get_data()
	if bytes_a!=aa.get_data() or bytes_a.size()!=bytes_b.size():
		return _fail("Unstable repeated control chase capture")
	var channels:=bytes_a.size()/(VIEW.x*VIEW.y)
	var crop:=Rect2i(rect.grow(4))
	var changed:=0
	var outside:=0
	var outside_samples: Array = []
	for i in VIEW.x*VIEW.y:
		var off:=i*channels
		var delta:=maxi(absi(bytes_a[off]-bytes_b[off]),maxi(absi(bytes_a[off+1]-bytes_b[off+1]),absi(bytes_a[off+2]-bytes_b[off+2])))
		if delta>0 and not crop.has_point(Vector2i(i%VIEW.x,i/VIEW.x)):
			outside+=1
			if outside_samples.size()<16:
				outside_samples.append([i%VIEW.x, i/VIEW.x, delta])
		if delta>=4:changed+=1
	print("GSA_OTA_SURVEY_CARGO_TIE_DOWN_RASTER ",label," ",changed," ",outside,
		" crop=",crop," outside_samples=",JSON.stringify(outside_samples))
	# Preserve both views even on a rejected comparison; do not change
	# the strict original acceptance criteria.
	if not _output.is_empty():
		if a.save_png(_output.path_join("survey-cargo-strap-"+label+"-before.png"))!=OK or b.save_png(_output.path_join("survey-cargo-strap-"+label+"-after.png"))!=OK:
			return _fail("Could not preserve cargo evidence")
	return outside==0 and changed>=8

func _image() -> Image:
	RenderingServer.force_draw(true,0.0)
	var img:=root.get_texture().get_image()
	return img if img!=null and img.get_size()==VIEW else null
