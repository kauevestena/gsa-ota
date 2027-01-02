extends "res://tests/old_center_preview_smoke.gd"
func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://pier-menu-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE);f.store_string('{"prior":"unchanged"}');f.close()
	var hash:=FileAccess.get_sha256(sentinel)
	change_scene_to_file(Title);await scene_changed
	for i in 8:await tap(KEY_TAB)
	if root.gui_get_focus_owner()==null or root.gui_get_focus_owner().name!="WaterfrontPierPreview":
		fail("Keyboard did not reach the pier preview");return
	await tap(KEY_ENTER)
	if current_scene==null or current_scene.scene_file_path!="res://city/waterfront_pier_preview.tscn":await scene_changed
	var city:=current_scene
	if city.get_node_or_null("WaterfrontPier/OriginalPierDeck")==null:
		fail("Pier title entered the wrong world");return
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal pier preview boarding failed");return
	if not await drive(car,Vector2(122.4,-180),city):fail("Pier preview initial avenue unavailable");return
	await stop()
	await tap(KEY_E)
	for i in 110:await physics_frame
	if car.occupied or not walker.is_on_floor():fail("Normal exit failed");return
	RenderingServer.render_loop_enabled=true
	var id:=city.get_instance_id();city=null;car=null;walker=null
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id) or FileAccess.get_sha256(sentinel)!=hash:
		fail("Preview failed retirement or changed save");return
	print("GSA_OTA_WATERFRONT_PIER_TITLE_PASS ",snappedf(_distance,.1))
	quit.call_deferred()
