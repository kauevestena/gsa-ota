extends SceneTree
## Disposable in-memory sources: test the tray only; no storage or export.

const Desk = preload("res://campaign/hist_01_custody_view.tscn")
const SRC_SIZE := Vector2i(640, 360)

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var desk := Desk.instantiate()
	root.add_child(desk)
	var rows: Array = []
	for i in 9:
		var image := Image.create_empty(SRC_SIZE.x, SRC_SIZE.y, false, Image.FORMAT_RGB8)
		image.fill(Color8(30 * i, 11 * i, 15))
		var bytes := image.save_png_to_buffer()
		rows.append({"png": bytes, "metadata": {"capture_id": "capture-%04d" % i,
			"intended_frontage": "facade_%02d" % i, "png_sha256": desk._png_sha(bytes)}})
	desk._records = rows
	desk._digest = "synthetic-tray-only"
	desk._from_office = true
	var pixel := Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
	desk.get_node("Image").texture = ImageTexture.create_from_image(pixel)
	desk._open_input_tray()
	if desk._tray_thumbs.size() != 4:
		_fail("Expected four thumbnails in the first tray page.")
		return
	for i in 8:
		_send(desk, KEY_RIGHT)
	if desk._tray_thumbs.size() != 8 or desk._tray_thumbs.has("capture-0000"):
		_fail("The tray cache must be bounded and discard its least recent thumb.")
		return
	# Same ID, but the exact disposable bytes are gone. Revisiting its page
	# must not restore a stale image from the previous visit.
	var retained: Dictionary = rows[4]
	rows[4] = retained.duplicate()
	rows[4].png = PackedByteArray()
	_send(desk, KEY_LEFT)
	var tile: TextureRect = desk.get_node("InputTray/Tiles").get_child(0).get_node("Image")
	if tile.texture != null:
		_fail("Missing source must stay unavailable, even after a cache hit.")
		return
	rows[4] = retained
	_send(desk, KEY_K)
	if not desk._tray_thumbs.is_empty() or not desk._tray_recent.is_empty():
		_fail("Closing the tray must release all derived thumbnails.")
		return
	desk._mask_draft = {"copy": desk._digest, "capture_id": rows[0].metadata.capture_id,
		"raw_sha": rows[0].metadata.png_sha256, "selected_ids": desk.selected_photo_ids(),
		"bounds": Rect2i(25, 20, 34, 30)}
	desk._open_input_tray()
	if not desk._tray_thumbs.is_empty() or not desk._tray_recent.is_empty():
		_fail("No thumbnail, even another source's, is reusable during a mask draft.")
		return
	_send(desk, KEY_K)
	print("GSA_OTA_PHOTO_TRAY_CACHE_PASS")
	quit()


func _send(desk: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	desk.route_key(event)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
