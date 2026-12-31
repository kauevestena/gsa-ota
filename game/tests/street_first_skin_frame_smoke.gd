extends SceneTree
## Sample the first rendered Street frame, rather than a later warm frame.

var _checked := false


func _initialize() -> void:
	RenderingServer.frame_post_draw.connect(_check_frame)
	_open_street.call_deferred()


func _open_street() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	await RenderingServer.frame_post_draw
	var start := current_scene.get_node("Center/Content/Street") as Button
	start.pressed.emit()


func _check_frame() -> void:
	if _checked or current_scene == null or current_scene.name != &"SaoDatum":
		return
	_checked = true
	var image := root.get_texture().get_image()
	if image.get_size() != Vector2i(960, 540):
		push_error("Expected a 960x540 first-frame witness")
		quit(1)
		return
	# At the default stationary camera, these samples lie on the back
	# of the sand vest. The bare background failed at 3/24 on baseline.
	var vest_samples := 0
	for x in range(470, 490, 5):
		for y in range(275, 316, 8):
			var color := image.get_pixel(x, y)
			if color.r8 > 85 and color.r8 > color.b8 + 15 and color.g8 > 70:
				vest_samples += 1
	var path := OS.get_environment("GSA_OTA_FIRST_FRAME_PNG")
	if not path.is_empty() and image.save_png(path) != OK:
		push_error("Could not save the first-frame witness")
		quit(1)
		return
	if vest_samples < 18:
		push_error("First Street frame is missing the surveyor's skinned vest (%d/24 samples)" % vest_samples)
		quit(1)
		return
	print("GSA_OTA_FIRST_SKIN_FRAME_PASS %d/24" % vest_samples)
	quit()
