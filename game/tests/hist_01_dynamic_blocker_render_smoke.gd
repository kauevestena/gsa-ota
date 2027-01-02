extends "res://tests/hist_01_photo_support_smoke.gd"
const DynamicStore:=preload("res://campaign/hist_01_evidence_store.gd")
func _run()->void:
	if DisplayServer.get_name()=="headless":return _fail("Native render required")
	if change_scene_to_file(TITLE)!=OK or not await _wait_for(TITLE):return _fail("No title")
	for i in 3:await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):return _fail("No briefing")
	await _tap(KEY_TAB);await _tap(KEY_ENTER)
	if not await _wait_for(RECON):return _fail("No Scout")
	await _drive(54);await _drive(21)
	var scene:=current_scene
	var cart:Node3D=scene.get_node("Cart")
	var blocker:=MeshInstance3D.new()
	blocker.name="ExposureMovingVehicle"
	var mesh:=BoxMesh.new();mesh.size=Vector3(4.2,1.5,1.73);blocker.mesh=mesh
	var material:=StandardMaterial3D.new();material.albedo_color=Color("#7a5050");blocker.material_override=material
	scene.add_child(blocker)
	blocker.add_to_group("hist01_dynamic_photo_blocker")
	blocker.global_position=Vector3(cart.global_position.x+30,.75,-2.4)
	var preview:Control=scene.get_node("HUD/PhotoPreview")
	var records:Array=[];var receipts:Array=[]
	for i in 4:
		if i==2:blocker.global_position.x=cart.global_position.x
		if i==3:blocker.global_position.x=cart.global_position.x+30
		await _tap(KEY_C)
		for j in 60:
			if preview.visible:break
			await process_frame
		var photo:Dictionary=scene.camera_observation_at(i)
		var receipt:Dictionary=scene.photo_support_at(i)
		if not preview.visible or photo.is_empty() or receipt.is_empty():return _fail("Missing real shutter "+str(i))
		records.append(photo);receipts.append(receipt)
		await _tap(KEY_ESCAPE)
	if receipts[0].candidate_cell_ids.is_empty() or receipts[1].candidate_cell_ids!=receipts[0].candidate_cell_ids \
			or receipts[2].candidate_cell_ids.size()>=receipts[0].candidate_cell_ids.size() or receipts[3].candidate_cell_ids!=receipts[0].candidate_cell_ids:
		return _fail("Clear/clear/vehicle/clear support wrong "+str(receipts.map(func(r):return r.candidate_cell_ids.size())))
	if records[0].png!=records[1].png or records[2].png==records[0].png or records[3].png!=records[0].png:
		return _fail("Actual pixel occlusion not witnessed")
	for i in 4:
		if scene.camera_observation_at(i)!=records[i] or scene.photo_support_at(i)!=receipts[i]:
			return _fail("Recollection modified prior raw exposure")
	for row in records:
		if row.metadata.schema!=Sensor.ENVIRONMENT_SCHEMA or not Sensor.valid_photo_environment(row.metadata.photo_environment):
			return _fail("Exposure-time environment missing")
	await _tap(KEY_U)
	var stored:=DynamicStore.load_slot(1)
	if stored.status!="verified" or stored.records!=records:return _fail("Actual custody did not preserve environmental evidence")
	# A malformed schema-3 environment cannot be accepted; existing
	# schema-2 records still follow the exact prior validation.
	var tampered:Array=records.duplicate(true)
	tampered[2].metadata.photo_environment.dynamic_blockers[0].bounds=AABB(Vector3.ZERO,Vector3(-1,1,1))
	if DynamicStore._valid_records(tampered):return _fail("Invalid blocker bounds entered protected custody")
	blocker.queue_free();await process_frame
	# Reenter the real Office after the car is gone. Select only the
	# dirty shutter; the review must retain captured geometry, not
	# the now-clear street or the warmed same-pose receipt.
	Engine.time_scale=12.0
	RenderingServer.render_loop_enabled=false
	await _drive(300)
	Engine.time_scale=1.0
	RenderingServer.render_loop_enabled=true
	await physics_frame
	await _tap(KEY_SPACE)
	var desk:Control=scene.get_node("HUD/CustodyView")
	if not desk.visible:return _fail("Real Office review not reached "+str(cart.position)+" "+scene.get_node("HUD/Status").text)
	await _tap(KEY_S);await _tap(KEY_RIGHT);await _tap(KEY_S);await _tap(KEY_RIGHT);await _tap(KEY_RIGHT);await _tap(KEY_S)
	if desk.selected_photo_ids()!=[records[2].metadata.capture_id]:return _fail("Dirty exposure selection failed "+str(desk.selected_photo_ids()))
	await _tap(KEY_J)
	var expected:="Geometry only: visible facades %d · candidate cells %d"%[receipts[2].simulated_visible_facades.size(),receipts[2].candidate_cell_ids.size()]
	if desk.get_node("ReviewStatus/Geometry").text!=expected:return _fail("Office recomputed current street instead of exposure geometry")
	if DynamicStore.load_slot(1).records!=records:return _fail("Review changed archived exposure")
	print("GSA_OTA_HIST01_DYNAMIC_CUSTODY_REVIEW_PASS ",records.size()," ",receipts[2].candidate_cell_ids.size())
	print("GSA_OTA_HIST01_DYNAMIC_NATIVE_SHUTTERS_PASS ",receipts[0].candidate_cell_ids.size()," ",receipts[2].candidate_cell_ids.size()," ",receipts[3].candidate_cell_ids.size())
	quit()
