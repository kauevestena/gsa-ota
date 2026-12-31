extends SceneTree
const Fixture=preload("res://campaign/hist03_relative_cases.json")
const Checks=preload("res://science/sidewalk_relative_checks.gd")
const BOARD:="res://campaign/university_offer_board.tscn"
const PRACTICE:="res://campaign/hist_03_relative_practice.tscn"
func _initialize():_run.call_deferred()
func _run()->void:
	root.size=Vector2i(960,540)
	var files:=DirAccess.get_files_at("user://")
	var dirs:=DirAccess.get_directories_at("user://")
	var native:="--render" in OS.get_cmdline_user_args()
	if native and DisplayServer.get_name()=="headless":return fail("Native evidence requires renderer")
	var data:Dictionary=Fixture.data
	if data.source_revision!="bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or data.cases.size()!=5 or data.relative_rmse_limit_m!=Checks.LIMIT_M:return fail("Source fixture differs")
	for example:Dictionary in data.cases:
		var r:=Checks.evaluate(data.reference_enu_m,example.measured_enu_m,data.pairs)
		if r.state!=example.expected.state or r.evaluated_pairs!=int(example.expected.evaluated_pairs):return fail("Relative pair state differs")
		if example.expected.relative_rmse_m==null:
			if r.relative_rmse_m!=null:return fail("Empty pair must report no RMSE")
		elif absf(r.relative_rmse_m-example.expected.relative_rmse_m)>1e-12:return fail("Relative RMSE differs")
	change_scene_to_file(BOARD);await scene_changed
	await process_frame;await process_frame
	var card:Control=current_scene.get_node("Center/Content")
	if not layout_ok(card):return fail("University board clipped")
	if not card.get_node("Back").has_focus():return fail("University focus missing")
	await tap(KEY_TAB,true)
	if not card.get_node("RelativePractice").has_focus():return fail("Practice not keyboard reachable")
	await tap(KEY_ENTER)
	if not await wait_scene(PRACTICE):return fail("Practice not opened")
	var page:Control=current_scene.get_node("Center/Content")
	await process_frame;await process_frame
	var english:=["RMSE 0.000 m · PASSES","RMSE 0.200 m · PASSES","RMSE 0.212 m · FAILS","RMSE 0.000 m · PASSES","RMSE missing · INSUFFICIENT DATA"]
	var portuguese:=["RMSE 0,000 m · PASSA","RMSE 0,200 m · PASSA","RMSE 0,212 m · NÃO PASSA","RMSE 0,000 m · PASSA","RMSE ausente · DADOS INSUFICIENTES"]
	var en_height:=["measured 0.15 m","measured 0.35 m","measured -0.15 m","measured missing","measured missing"]
	var en_width:=["measured 2.50 m","measured 2.70 m","measured 2.50 m","measured 2.50 m","measured missing"]
	var pt_width:=["medida 2,50 m","medida 2,70 m","medida 2,50 m","medida 2,50 m","medida ausente"]
	var pt_height:=["medida 0,15 m","medida 0,35 m","medida -0,15 m","medida ausente","medida ausente"]
	for locale in 2:
		for i in 5:
			await process_frame
			if not layout_ok(page) or not page.get_node("Options/Case").has_focus():return fail("Practice clipped or focus lost")
			if page.get_node("Result").text!=(english[i] if locale==0 else portuguese[i]) or not page.get_node("Height").text.contains(en_height[i] if locale==0 else pt_height[i]) or not page.get_node("Width").text.contains(en_width[i] if locale==0 else pt_width[i]) or not page.get_node("Note").text.begins_with(str(int(data.cases[i].expected.evaluated_pairs))):return fail("Case text differs: "+str([locale,i,page.get_node("Result").text,page.get_node("Height").text]))
			if native and i==2 and not await screenshot("sidewalk-relative-en" if locale==0 else "sidewalk-relative-pt"):return fail("Screenshot unavailable")
			await tap(KEY_ENTER)
		if locale==0:
			await tap(KEY_TAB)
			if not page.get_node("Options/Language").has_focus():return fail("Language not reachable")
			await tap(KEY_ENTER)
			await tap(KEY_TAB,true)
	await tap(KEY_ESCAPE)
	if not await wait_scene(BOARD):return fail("Back to University failed")
	if DirAccess.get_files_at("user://")!=files or DirAccess.get_directories_at("user://")!=dirs:return fail("Read-only practice wrote user data")
	print("GSA_OTA_HIST03_RELATIVE_PRACTICE_PASS 5 2")
	if native:print("GSA_OTA_HIST03_RELATIVE_PRACTICE_NATIVE_PASS 2")
	unload_current_scene();await process_frame;quit(0)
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

