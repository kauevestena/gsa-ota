extends SceneTree

const REGIONAL := "res://campaign/regional_landmark_notes.tscn"
const ARCHIVE := "res://campaign/collectible_coordinate_archive.tscn"
const C := preload("res://campaign/original_collectible_coordinates.gd")
var _render := "--render" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _tap(code: Key) -> void:
	for v in [true,false]:
		var event := InputEventKey.new()
		event.keycode=code;event.physical_keycode=code;event.pressed=v
		Input.parse_input_event(event);Input.flush_buffered_events()
		await process_frame


func _fit() -> bool:
	await process_frame
	var panel: Control = current_scene.get_node("Center/Content")
	if not root.get_visible_rect().grow(-8).encloses(panel.get_global_rect()):
		push_error("Coordinate archive panel clipped: "+str(panel.get_global_rect()))
		return false
	for child: Control in panel.get_children():
		if child.visible and not root.get_visible_rect().grow(-8).encloses(child.get_global_rect()):
			push_error("Coordinate archive item clipped: "+str(child.name))
			return false
	return true


func _shot(label: String) -> void:
	if not _render: return
	await RenderingServer.frame_post_draw
	var f := root.get_texture().get_image()
	assert(f != null and f.get_size()==Vector2i(960,540))
	assert(f.save_png(OS.get_environment("GSA_OTA_STREET_CAPTURE").path_join("collectible-"+label+".png"))==OK)


func _format(row: Dictionary,pt: bool) -> String:
	var p: PackedFloat64Array = row.position_enu_m
	var s := "E %+.1f / N %+.1f / U %+.1f m" % [p[0]-C.ORIGIN[0],p[1]-C.ORIGIN[1],p[2]-C.ORIGIN[2]]
	return s.replace(".",",") if pt else s


func _run() -> void:
	root.size=Vector2i(960,540)
	var files:=DirAccess.get_files_at("user://")
	var dirs:=DirAccess.get_directories_at("user://")
	change_scene_to_file(REGIONAL);await scene_changed
	assert(root.gui_get_focus_owner().name=="Back")
	for i in 14:
		await _tap(KEY_TAB)
		if root.gui_get_focus_owner().name=="CoordinateArchive":break
	assert(root.gui_get_focus_owner().name=="CoordinateArchive")
	await _tap(KEY_ENTER)
	if current_scene.scene_file_path!=ARCHIVE:await scene_changed
	assert(current_scene.scene_file_path==ARCHIVE)
	var panel: VBoxContainer=current_scene.get_node("Center/Content")
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(C.PATH))
	assert(FileAccess.get_sha256(C.PATH)==C.SHA256)
	for lang in 2:
		if lang==1:panel.get_node("Tabs/Language").pressed.emit()
		var pt:=lang==1
		panel.get_node("Tabs/Landmarks").pressed.emit()
		assert(await _fit())
		var rows: PackedStringArray=panel.get_node("Rows").text.split("\n")
		assert(rows.size()==8)
		for i in data.landmarks.size():
			var ref:=C.landmark(data.landmarks[i].id)
			assert(rows[i].contains(_format(ref,pt)))
			assert(rows[i].contains(("Ativo no MVP original" if pt else "Original MVP active") if ref.available_in_original_mvp else ("Indisponível no MVP original" if pt else "Unavailable in original MVP")))
		await _shot("landmarks-pt" if pt else "landmarks-en")
		panel.get_node("Tabs/Cards").pressed.emit()
		assert(await _fit())
		rows=panel.get_node("Rows").text.split("\n")
		assert(rows.size()==6)
		for i in data.projection_cards.size():
			assert(rows[i].contains(_format(C.projection_card(data.projection_cards[i].id),pt)) and rows[i].contains("0 Coords"))
		if not pt:await _shot("cards-en")
		panel.get_node("Tabs/Eggs").pressed.emit()
		for day: Dictionary in data.golden_eggs.rotation_witnesses:
			panel.get_node("Day/Index").value=day.day_index
			await process_frame
			rows=panel.get_node("Rows").text.split("\n")
			assert(rows.size()==5)
			for i in 5:
				var ref:=C.egg(int(day.day_index),i)
				assert(rows[i].contains(ref.id) and rows[i].contains(_format(ref,pt)))
		assert(await _fit())
		if pt:await _shot("eggs-pt")
	panel.get_node("Back").grab_focus()
	await _tap(KEY_ENTER)
	if current_scene.scene_file_path!=REGIONAL:await scene_changed
	assert(current_scene.scene_file_path==REGIONAL and root.gui_get_focus_owner().name=="Back")
	assert(files==DirAccess.get_files_at("user://") and dirs==DirAccess.get_directories_at("user://"))
	print("GSA_OTA_COLLECTIBLE_COORDINATE_ARCHIVE_PASS 8 6 40 2")
	quit()
