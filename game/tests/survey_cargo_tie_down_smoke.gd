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
	var stock:=ArrayMesh.new()
	arrays[Mesh.ARRAY_INDEX]=stock_indices
	stock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if live.shadow_mesh!=null:
		var shadow_arr:=live.shadow_mesh.surface_get_arrays(0)
		var shadow_v: PackedVector3Array=shadow_arr[Mesh.ARRAY_VERTEX]
		var shadow_i: PackedInt32Array=shadow_arr[Mesh.ARRAY_INDEX]
		var shadow_keep:=PackedInt32Array()
		for i in range(0,shadow_i.size(),3):
			if not _is_cargo_tie_down(shadow_v[shadow_i[i]],shadow_v[shadow_i[i+1]],shadow_v[shadow_i[i+2]]):
				for k in 3:shadow_keep.append(shadow_i[i+k])
		if shadow_i.size()-shadow_keep.size()!=60:
			_fail("Shadow geometry lost bounded strap faces")
			return
		shadow_arr[Mesh.ARRAY_INDEX]=shadow_keep
		var proxy:=ArrayMesh.new()
		proxy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shadow_arr)
		stock.shadow_mesh=proxy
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
	print("GSA_OTA_SURVEY_CARGO_TIE_DOWN_FRAMING_PASS 2" if _census else "GSA_OTA_SURVEY_CARGO_TIE_DOWN_NATIVE_PASS 2")
	quit()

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
