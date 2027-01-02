extends "res://tests/hist_01_photo_support_smoke.gd"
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
	print("GSA_OTA_HIST01_DYNAMIC_NATIVE_SHUTTERS_PASS ",receipts[0].candidate_cell_ids.size()," ",receipts[2].candidate_cell_ids.size()," ",receipts[3].candidate_cell_ids.size())
	quit()
