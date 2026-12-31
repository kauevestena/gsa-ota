extends SceneTree
const TITLE := "res://Title.tscn"
const STORY := "res://campaign/story_briefing.tscn"
const INTRO := "res://campaign/campaign_intro.tscn"

func _initialize() -> void:
	_run.call_deferred()

func _tap(code: Key) -> void:
	for v in [true,false]:
		var event := InputEventKey.new()
		event.keycode=code;event.physical_keycode=code;event.pressed=v
		Input.parse_input_event(event);Input.flush_buffered_events()
		await process_frame

func _shot(label: String) -> void:
	if not "--render" in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	var f := root.get_texture().get_image()
	assert(f != null and f.get_size()==Vector2i(960,540))
	assert(f.save_png(OS.get_environment("GSA_OTA_STREET_CAPTURE").path_join("campaign-intro-"+label+".png"))==OK)

func _fit(panel: Control) -> bool:
	await process_frame
	if not root.get_visible_rect().grow(-8).encloses(panel.get_global_rect()):
		push_error("Panel clipped: "+str(panel.get_global_rect()))
		return false
	for c: Control in panel.get_children():
		if not root.get_visible_rect().grow(-8).encloses(c.get_global_rect()):
			push_error("Child clipped: "+str(c.name)+" "+str(c.get_global_rect()))
			return false
	return true

func _run() -> void:
	root.size=Vector2i(960,540)
	var files:=DirAccess.get_files_at("user://")
	var dirs:=DirAccess.get_directories_at("user://")
	change_scene_to_file(TITLE);await scene_changed
	for i in 3:await _tap(KEY_TAB)
	assert(root.gui_get_focus_owner().name=="StoryBriefing")
	await _tap(KEY_ENTER)
	if current_scene.scene_file_path!=STORY:await scene_changed
	assert(current_scene.scene_file_path==STORY)
	if not await _fit(current_scene.get_node("Center/Content")):
		quit(1);return
	assert(root.gui_get_focus_owner().name=="Back")
	for i in 15:
		await _tap(KEY_TAB)
		if root.gui_get_focus_owner().name=="CampaignIntro":break
	assert(root.gui_get_focus_owner().name=="CampaignIntro")
	await _tap(KEY_ENTER)
	if current_scene.scene_file_path!=INTRO:await scene_changed
	assert(current_scene.scene_file_path==INTRO)
	var panel: Control=current_scene.get_node("Center/Content")
	assert(root.gui_get_focus_owner().name=="Back")
	var terms := [["cartographic engineering","Unemployed and penniless","grandmother","MMS van","land grabbing","quality control","instead of fighting","Coords","does not start"],
		["Engenharia Cartográfica","Sem emprego e sem dinheiro","avó","van MMS","grilagem","controle de qualidade","em vez de combater","Coords","não inicia"]]
	for lang in 2:
		if not await _fit(panel):
			quit(1);return
		var s: String=""
		for n in ["Inheritance","Conflict","Goal","Scope"]:s+=panel.get_node(n).text+" "
		for term: String in terms[lang]:assert(s.contains(term))
		await _shot("en" if lang==0 else "pt")
		if lang==0:
			await _tap(KEY_TAB)
			assert(root.gui_get_focus_owner().name=="Language")
			await _tap(KEY_ENTER)
	await _tap(KEY_ESCAPE)
	if current_scene.scene_file_path!=STORY:await scene_changed
	assert(current_scene.scene_file_path==STORY and root.gui_get_focus_owner().name=="Back")
	assert(files==DirAccess.get_files_at("user://") and dirs==DirAccess.get_directories_at("user://"))
	print("GSA_OTA_ORIGINAL_CAMPAIGN_INTRO_PASS 2")
	quit()
