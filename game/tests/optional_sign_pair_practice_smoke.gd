extends SceneTree
const Fixture=preload("res://campaign/proc_placas_relative_pairs.json")
const Checks=preload("res://science/optional_sign_pairs.gd")
const BRIEF:="res://campaign/hist_04_reference_briefing.tscn"
const PRACTICE:="res://campaign/optional_sign_pair_practice.tscn"
func _initialize():_run.call_deferred()
func _run()->void:
	root.size=Vector2i(960,540)
	var data:Dictionary=Fixture.data
	if data.source_revision!="bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or data.offer_seed!=0 or data.cases.size()!=6 or data.assigned_ids!=["sign_02","sign_04","sign_05"] or data.relative_rmse_limit_m!=Checks.LIMIT_M:return fail("Original reference fixture differed")
	for case:Dictionary in data.cases:
		var r:=Checks.evaluate(data.assigned_ids,data.reference_enu_m,case.measured_enu_m)
		var e:Dictionary=case.expected
		for k in ["evaluated_pairs","relative_status","all_assigned_present","review_pass_if_other_gates_pass"]:
			if r[k]!=e[k]:return fail("Case state differs: "+str([case.id,k]))
		for k in ["relative_rmse_m","horizontal_diagnostic_rmse_m"]:
			if e[k]==null:
				if r[k]!=null:return fail("Empty pairs must be insufficient")
			elif r[k]==null or absf(r[k]-e[k])>1e-12:return fail("RMSE differs: "+str([case.id,k]))
		for i in r.pairs.size():
			for k in ["first","second"]:
				if r.pairs[i][k]!=e.pairs[i][k]:return fail("Adjacent IDs changed")
			for k in ["distance_3d_m","horizontal_m"]:
				if absf(r.pairs[i][k]-e.pairs[i][k])>1e-12:return fail("Adjacent length changed")
	var files:=DirAccess.get_files_at("user://")
	var dirs:=DirAccess.get_directories_at("user://")
	change_scene_to_file(BRIEF);await scene_changed
	await process_frame;await process_frame
	var card:Control=current_scene.get_node("Center/Content")
	if not card.get_node("Back").has_focus() or not layout_ok(card):return fail("Historical briefing clipped or focus changed")
	await tap(KEY_TAB)
	if not card.get_node("ArchiveOptions/Original").has_focus():return fail("Original dialogue focus changed")
	await tap(KEY_TAB)
	if not card.get_node("ArchiveOptions/OptionalSignPairs").has_focus():return fail("Optional exercise not keyboard reachable")
	await tap(KEY_ENTER)
	if not await wait_scene(PRACTICE):return fail("Practice not opened")
	var page:Control=current_scene.get_node("Center/Content")
	await process_frame;await process_frame
	var en:=["RMSE 3D 0.000 m · PASSES","RMSE 3D 0.272 m · FAILS","RMSE 3D missing · INSUFFICIENT DATA","RMSE 3D 0.000 m · PASSES","RMSE 3D 0.149 m · PASSES","RMSE 3D 0.151 m · FAILS"]
	var pt:=["RMSE 3D 0,000 m · PASSA","RMSE 3D 0,272 m · NÃO PASSA","RMSE 3D ausente · DADOS INSUFICIENTES","RMSE 3D 0,000 m · PASSA","RMSE 3D 0,149 m · PASSA","RMSE 3D 0,151 m · NÃO PASSA"]
	var native:bool="--render" in OS.get_cmdline_user_args()
	if native and DisplayServer.get_name()=="headless":return fail("Native drawing required")
	for locale in 2:
		for i in 6:
			await process_frame
			if not layout_ok(page) or not page.get_node("Options/Case").has_focus():return fail("Worksheet clipped or focus lost")
			if page.get_node("Result").text!=(en[i] if locale==0 else pt[i]):return fail("Metric text differs")
			if i==1 and (not page.get_node("Diagnostic").text.contains("0.000" if locale==0 else "0,000") or not page.get_node("Pairs").text.contains("5.385" if locale==0 else "5,385")):return fail("Height-only diagnostic lost")
			if i==2 and (page.get_node("Pairs").text.contains("02–05") or not page.get_node("Positions").text.contains("04:")):return fail("Missing middle was bridged")
			if i==3 and not page.get_node("Coverage").text.contains("Incomplete" if locale==0 else "incompleto"):return fail("Missing endpoint coverage lost")
			if native and i==1 and not await screenshot("optional-sign-pairs-en" if locale==0 else "optional-sign-pairs-pt"):return fail("Screenshot unavailable")
			await tap(KEY_ENTER)
		if locale==0:
			await tap(KEY_TAB)
			if not page.get_node("Options/Language").has_focus():return fail("Language focus lost")
			await tap(KEY_ENTER);await tap(KEY_TAB,true)
	await tap(KEY_ESCAPE)
	if not await wait_scene(BRIEF) or not current_scene.get_node("Center/Content/Back").has_focus():return fail("Historical briefing return failed")
	if DirAccess.get_files_at("user://")!=files or DirAccess.get_directories_at("user://")!=dirs:return fail("Practice wrote user state")
	print("GSA_OTA_OPTIONAL_SIGN_PAIRS_PASS 6 2")
	if native:print("GSA_OTA_OPTIONAL_SIGN_PAIRS_NATIVE_PASS 2")
	unload_current_scene();await process_frame;quit()
func layout_ok(card:Control)->bool:
	if not Rect2(Vector2.ZERO,root.size).grow(-12).encloses(card.get_global_rect()):return false
	for child in card.get_children():
		if child is Control and child.visible and not card.get_global_rect().grow(.1).encloses(child.get_global_rect()):return false
	return true
func tap(code:Key,shift:=false)->void:
	var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.shift_pressed=shift;e.pressed=true
	Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	e=e.duplicate();e.pressed=false;Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
func wait_scene(path:String)->bool:
	for i in 20:
		if current_scene!=null and current_scene.scene_file_path==path:return true
		await process_frame
	return false
func screenshot(name:String)->bool:
	await process_frame;await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var path:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
	return not path.is_empty() and img!=null and img.get_size()==Vector2i(960,540) and img.save_png(path.path_join(name+".png"))==OK
func fail(s:String):push_error(s);quit(1)
