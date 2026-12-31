extends SceneTree
const Catalog=preload("res://campaign/hist11_original_field_cues.json")
const PRACTICE:="res://campaign/hist_11_reference_briefing.tscn"
const ARCHIVE:="res://campaign/hist_11_field_cue_archive.tscn"
func _initialize():run.call_deferred()
func run():
	root.size=Vector2i(960,540)
	var before:=DirAccess.get_files_at("user://");var folders:=DirAccess.get_directories_at("user://")
	change_scene_to_file(PRACTICE);await scene_changed;await process_frame
	var card:Control=current_scene.get_node("Center/Content")
	if not layout_ok(card) or not card.get_node("Back").has_focus():return fail("Original finale layout")
	card.get_node("Practice/Language").pressed.emit();await process_frame
	if not layout_ok(card):return fail("Portuguese finale layout")
	card.get_node("Practice/Language").pressed.emit();await process_frame
	for name in ["FinalePad","FinaleOffice","FinalePointView","Language","FinaleFieldCues"]:
		await tap(KEY_TAB)
		if root.gui_get_focus_owner()==null or root.gui_get_focus_owner().name!=name:return fail("Keyboard path "+name)
	await tap(KEY_ENTER)
	if not await wait_for(ARCHIVE):return fail("Archive not open")
	card=current_scene.get_node("Center/Content")
	var groups:=[[0,1],[2,3,8,9],[4,5,6,7,10,11],[12,13]]
	var native:bool="--render" in OS.get_cmdline_user_args()
	if native and DisplayServer.get_name()=="headless":return fail("Native draw required")
	if Catalog.data.mission_id!="HIST-11" or Catalog.data.cues.size()!=14:return fail("Cue identity")
	for locale in 2:
		for group in 4:
			for i in groups[group].size():
				await process_frame
				var c:Dictionary=Catalog.data.cues[groups[group][i]]
				if not layout_ok(card) or card.get_node("CueText").text!=c.text["en-US" if locale==0 else "pt-BR"]:return fail("Cue or layout changed "+c.id)
				if c.kind in ["status","status_label","review_label","display_label"] and not card.get_node("CueType").text.contains("template" if locale==0 else "Modelo"):return fail("Conditional notice not labeled")
				if native and i==0:
					if not await shot("finale-field-%s-%s"%[["briefing","collection","review","calendar"][group],"en" if locale==0 else "pt"]):return fail("Screenshot")
				card.get_node("Options/Cue").pressed.emit()
			card.get_node("Options/Group").pressed.emit()
		if locale==0:card.get_node("Options/Language").pressed.emit()
	await tap(KEY_ESCAPE)
	if not await wait_for(PRACTICE) or not current_scene.get_node("Center/Content/Back").has_focus():return fail("Back")
	if before!=DirAccess.get_files_at("user://") or folders!=DirAccess.get_directories_at("user://"):return fail("Wrote save")
	print("GSA_OTA_HIST11_FIELD_CUE_ARCHIVE_PASS 14 2")
	if native:print("GSA_OTA_HIST11_FIELD_CUE_NATIVE_PASS 8")
	unload_current_scene();await process_frame;quit()
func layout_ok(card:Control)->bool:
	if not Rect2(Vector2.ZERO,root.size).grow(-12).encloses(card.get_global_rect()):return false
	for child in card.get_children():
		if child is Control and child.visible and not card.get_global_rect().grow(.1).encloses(child.get_global_rect()):return false
	return true
func tap(code:Key):
	var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=true
	Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	e=e.duplicate();e.pressed=false;Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
func wait_for(path:String)->bool:
	for i in 20:
		if current_scene!=null and current_scene.scene_file_path==path:return true
		await process_frame
	return false
func shot(name:String)->bool:
	await process_frame;await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var path:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
	return not path.is_empty() and img!=null and img.get_size()==Vector2i(960,540) and img.save_png(path.path_join(name+".png"))==OK
func fail(s:String):push_error(s);quit(1)
