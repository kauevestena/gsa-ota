extends "res://tests/drive_survey_smoke.gd"
## Compare eight original decorative marker transforms against the two
## production draw groups, through the same stop-and-go survey route.
const Survey = preload("res://street/street_survey.gd")
const VIEW := Vector2i(960, 540)
var _geometry_only := "--geometry-only" in OS.get_cmdline_user_args()
var _stock: Node3D
var _groups: Array[MultiMeshInstance3D] = []


func _run() -> void:
	root.size = VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	await scene_changed
	var survey := current_scene.get_node("StreetSurvey") as Node3D
	var panels: Array[Vector3] = []
	for feature in Survey.Job.Contract.FEATURES:
		var center: Array = Survey.Job.SCENE[feature]
		panels.append(survey._street_position(Vector3(center[0],center[1],center[2])))
	var marks: Array[Vector3] = []
	for east in [-3.0,-1.5,0.0,1.5,3.0]:
		marks.append(survey._street_position(Vector3(east,10.0,-0.318)))
	if survey._route_map.near_marks != marks:
		return _fail("Original route map centers changed")
	_stock = Node3D.new()
	_stock.name = "LegacyMarkerWitness"
	survey.add_child(_stock)
	_stock.hide()
	if not _scope(survey,"SurveyPanelMarkers",panels,Vector3(.045,2,2),Color("#63776b")) \
			or not _scope(survey,"SurveyNearMarkers",marks,Vector3(.35,.018,.35),Color("#b89053")):
		return _fail("Marker batch changed an original cue")
	print("GSA_OTA_SURVEY_MARKER_BATCH_SCOPE_PASS ", panels.size()+marks.size(), " 2")
	if _geometry_only:
		unload_current_scene()
		for i in 4:await process_frame
		quit()
		return
	if DisplayServer.get_name()=="headless":
		return _fail("Native marker benchmark requires a renderer")
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	await _tap(KEY_E)
	if not await BoardingWait.until_seated(self,car):
		return _fail("Ordinary car entry failed")
	await _tap(KEY_F)
	for target: Vector2 in APPROACH:
		if not await _drive_or_fail(car,target):return
	var saw_reduction := false
	for target: Vector2 in [NEAR_VIEWS[0], NEAR_VIEWS[2]]:
		if not await _drive_or_fail(car,target,true):return
		await _stop()
		RenderingServer.render_loop_enabled=false
		var result := _measure()
		RenderingServer.render_loop_enabled=true
		if result.is_empty():return _fail("Native marker comparison diverged")
		saw_reduction = saw_reduction or result.drawcall_reduction>0
		print("GSA_OTA_SURVEY_MARKER_BATCH_NATIVE_RESULT ",JSON.stringify(result))
	if not saw_reduction:return _fail("No observed draw-call reduction at the ordinary stops")
	_stock.hide()
	for batch in _groups:batch.show()
	await _stop()
	_key(KEY_ESCAPE,true)
	await scene_changed
	_key(KEY_ESCAPE,false)
	await RenderingServer.frame_post_draw
	for i in 4:await process_frame
	print("GSA_OTA_SURVEY_MARKER_BATCH_NATIVE_PASS 2")
	quit.call_deferred()


func _scope(survey:Node3D,label:String,centers:Array[Vector3],size:Vector3,color:Color)->bool:
	var batch := survey.get_node_or_null(label) as MultiMeshInstance3D
	if batch==null or batch.multimesh.instance_count!=centers.size() \
			or batch.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			or (batch.multimesh.mesh as BoxMesh).size!=size:
		return false
	var mat := batch.material_override as StandardMaterial3D
	if mat==null or mat.albedo_color!=color:return false
	var bounds:=AABB(centers[0]-size*.5,size)
	for i in centers.size():
		var expected := Transform3D(Basis.IDENTITY,centers[i])
		if Survey._marker_transforms(centers)[i]!=expected:
			return false
		# The dummy headless renderer has no instance-transform readback.
		# Native checks require the renderer to return the exact values.
		if DisplayServer.get_name()!="headless" and batch.multimesh.get_instance_transform(i)!=expected:
			return false
		bounds=bounds.merge(AABB(centers[i]-size*.5,size))
		var marker:=MeshInstance3D.new()
		var mesh:=BoxMesh.new();mesh.size=size;marker.mesh=mesh
		var paint:=StandardMaterial3D.new();paint.albedo_color=color;marker.material_override=paint
		marker.position=centers[i];marker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stock.add_child(marker)
	if batch.multimesh.custom_aabb!=bounds:return false
	_groups.append(batch)
	return true


func _draw(stock:bool)->Dictionary:
	_stock.visible=stock
	for batch in _groups:batch.visible=not stock
	var start:=Time.get_ticks_usec()
	RenderingServer.force_draw(true,0.0)
	var submitted:=Time.get_ticks_usec()
	var image:=root.get_texture().get_image()
	if image==null or image.get_size()!=VIEW:return {}
	return {"image":image.get_data(),"draw_us":submitted-start,"readback_us":Time.get_ticks_usec()-start,
		"drawcalls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}


func _measure()->Dictionary:
	var stock:=_draw(true)
	var batch:=_draw(false)
	if stock.is_empty() or batch.is_empty() or stock.image!=batch.image:return {}
	var expected:PackedByteArray=stock.image
	var pairs:=[];var reductions:Array[int]=[]
	for i in 8:
		var pair:Dictionary={}
		for legacy:bool in ([true,false] if i%2==0 else [false,true]):
			var current:=_draw(legacy)
			if current.is_empty() or current.image!=expected:return {}
			current.erase("image")
			pair["stock" if legacy else "batch"]=current
		reductions.append(pair.stock.drawcalls-pair.batch.drawcalls)
		pairs.append(pair)
	if reductions.min()!=reductions.max() or reductions.min()<0:return {}
	return {"drawcall_reduction":reductions[0],"pairs":pairs}
