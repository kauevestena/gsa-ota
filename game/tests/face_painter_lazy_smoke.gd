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
	# Release harness-owned scene/resource references before the engine
	# queues the normal Title transition. Keep the lazy-painter checks
	# above entirely unchanged and require actual Street retirement.
	var street_id:=current_scene.get_instance_id()
	model=null
	face=null
	button=null
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(street_id) or current_scene.scene_file_path!="res://Title.tscn":
		return _fail("Street did not retire after lazy painter check")
	print("GSA_OTA_FACE_PAINTER_NORMAL_EXIT_PASS")
	quit.call_deferred()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
