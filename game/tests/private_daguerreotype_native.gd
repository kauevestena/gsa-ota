extends SceneTree

const HUD_MARK := Rect2i(25,133,46,30)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var folder := OS.get_environment("GSA_PRIVATE_EVIDENCE_SHOTS")
	if folder.is_empty() or DisplayServer.get_name()=="headless":
		push_error("Native comparison needs an isolated screenshot directory and display")
		quit(1); return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	for i in 30:
		await physics_frame
	var scene := current_scene
	var hud := scene.get_node("HUD")
	var settings := hud.get_node("StreetDisplaySettings")
	var mark := ColorRect.new()
	mark.position=Vector2(HUD_MARK.position)
	mark.size=Vector2(HUD_MARK.size)
	mark.color=Color("#36ad70")
	mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(mark)
	paused=true
	await RenderingServer.frame_post_draw
	var baseline:=root.get_texture().get_image()
	if baseline==null or baseline.is_empty() or baseline.get_size()!=Vector2i(960,540):
		_fail("Unexpected native screenshot size"); return
	if baseline.save_png(folder.path_join("off.png"))!=OK:
		_fail("Couldn't save the baseline display"); return
	for example in [["sepia", true,false],["dither",false,true],["both",true,true],["restored",false,false]]:
		settings._sepia.button_pressed=example[1]
		settings._dither.button_pressed=example[2]
		await RenderingServer.frame_post_draw
		var result:=root.get_texture().get_image()
		if result==null or result.is_empty() or result.save_png(folder.path_join(example[0]+".png"))!=OK:
			_fail("Couldn't save "+example[0]); return
		if result.get_region(HUD_MARK).get_data()!=baseline.get_region(HUD_MARK).get_data():
			_fail("The survey HUD layer acquired the Street filter"); return
		if (result.get_data()==baseline.get_data())!=(example[0]=="restored"):
			_fail("The display did not change/restore as expected: "+example[0]); return
		print("GSA_OTA_PRIVATE_DAGUERREOTYPE_NATIVE_WITNESS ", example[0])
	paused=false
	print("GSA_OTA_PRIVATE_DAGUERREOTYPE_NATIVE_PASS 4")
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
