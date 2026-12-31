extends SceneTree
const PATH := "res://street/street_face_painter.gd"
const FACE := "res://street/street_face.gd"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if ResourceLoader.has_cached(PATH):
		return _fail("Painter loaded at Title")
	var button: Button = current_scene.get_node("Center/Content/Street")
	button.pressed.emit()
	await scene_changed
	var face: Script=load(FACE)
	if ResourceLoader.has_cached(PATH) or face._painter!=null or not ResourceLoader.exists(PATH,"Script") or not face._bank.is_empty():
		return _fail("Stock Street should consume the verified six shells without the painter")
	if "--expect-tokenized" in OS.get_cmdline_user_args() and face.has_source_code():
		return _fail("Expected tokenized package script")
	var model=face.mesh(1.015,.985,0,Color("#a67f61"))
	if model==null or face._painter==null or not ResourceLoader.has_cached(PATH):
		return _fail("Custom key must load original painter")
	if "--expect-tokenized" in OS.get_cmdline_user_args() and face._painter.has_source_code():
		return _fail("Expected tokenized lazy painter")
	print("GSA_OTA_FACE_PAINTER_LAZY_PASS 6")
	unload_current_scene()
	for i in 4: await process_frame
	quit()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
