extends SceneTree
## Disposable in-memory sources: test the tray only; no storage or export.

const Desk = preload("res://campaign/hist_01_custody_view.tscn")
const SRC_SIZE := Vector2i(640, 360)
const MASK := preload("res://campaign/hist_01_mask_preview.gd")
const Store := preload("res://campaign/hist_01_evidence_store.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var one_cpu := "--expect-one-cpu" in OS.get_cmdline_user_args()
	if one_cpu and (not OS.has_feature("linux") or Store._can_split_gallery_decode()):
		return _fail("Expected one allowed Linux CPU for thumbnail replay")
	var desk := Desk.instantiate()
	root.add_child(desk)
	var rows: Array = []
	for i in 9:
		var image := Image.create_empty(SRC_SIZE.x, SRC_SIZE.y, false, Image.FORMAT_RGB8)
		image.fill(Color8(30 * i, 11 * i, 15))
		# Off-grid edges catch rounding differences in the exact 2x sampling.
		image.fill_rect(Rect2i(17 + i, 23, 95, 91), Color8(3 + i, 160 - i, 239))
		image.fill_rect(Rect2i(313, 144 + i, 211, 73), Color8(224 - i, 31, 57 + i))
		var bytes := image.save_png_to_buffer()
		rows.append({"png": bytes, "metadata": {"capture_id": "capture-%04d" % i,
			"intended_frontage": "facade_%02d" % i, "png_sha256": desk._png_sha(bytes)}})
	desk._records = rows
	desk._digest = "synthetic-tray-only"
	desk._from_office = true
	var pixel := Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
	desk.get_node("Image").texture = ImageTexture.create_from_image(pixel)
	# Opening the protected tray after viewing two inputs must reuse
	# detached originals only for those exact PNG bytes.
	var original: Dictionary = desk._raw_image(rows[0])
	desk._raw_image(rows[1])
	var copy0: Image = desk._thumbnail_original(rows[0])
	if copy0 == null or copy0 == original.pixels or copy0.get_data() != original.pixels.get_data():
		_fail("A thumbnail must own its copy of the decoded raw image.")
		return
	copy0.resize(16, 9)
	if original.pixels.get_size() != SRC_SIZE or desk._thumbnail_original(rows[2]) != null:
		_fail("Thumbnail resizing mutated the original, or an unread image became cached.")
		return
	var mismatch: Dictionary = rows[0].duplicate()
	mismatch.png = rows[2].png
	if desk._thumbnail_original(mismatch) != null:
		_fail("A repeated ID with new bytes must not reuse a decoded original.")
		return
	desk._open_input_tray()
	if desk._tray_thumbs.size() != 4 or not _exact_page(desk, rows, Rect2i()):
		_fail("Expected four ordered thumbnails matching serial raw decode.")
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
	if desk._tray_thumbs.size() != 3 or desk._tray_thumbs.has(rows[0].metadata.capture_id) \
			or not _exact_page(desk, rows, desk._mask_draft.bounds):
		_fail("The active draft must remain opaque while only other exact raw thumbnails are cached.")
		return
	_send(desk, KEY_K)
	desk._clear_mask_draft()
	var retake: Dictionary = rows[2].duplicate(true)
	retake.png = rows[0].png.duplicate()
	retake.metadata.png_sha256 = rows[0].metadata.png_sha256
	rows[2] = retake
	desk._open_input_tray()
	var textures := desk.get_node("InputTray/Tiles")
	if not _exact_page(desk, rows, Rect2i()) or desk._tray_thumbs.size() != 4 \
			or not textures.get_child(2).get_node("Caption").text.contains("#0002"):
		_fail("A retake must keep its distinct caption and exact pixels.")
		return
	if OS.get_processor_count() >= 2 and not OS.has_feature("web"):
		# Fill the fixture's CPU decode pass without using the tray's LRU.
		desk._tray_thumbs.clear()
		var prepared: Dictionary = desk._prepare_tray_page(0)
		if not prepared.has_all([0, 1, 2, 3]) or prepared[0] == null \
				or prepared[0] != prepared[2] or prepared[0] == prepared[1]:
			_fail("Only byte-identical retakes may share this page's thumbnail decode.")
			return
	_send(desk, KEY_K)
	desk._mask_draft = {"copy": desk._digest, "capture_id": rows[0].metadata.capture_id,
		"raw_sha": rows[0].metadata.png_sha256, "selected_ids": desk.selected_photo_ids(),
		"bounds": Rect2i(25, 20, 34, 30)}
	desk._open_input_tray()
	if not _exact_page(desk, rows, desk._mask_draft.bounds) or desk._tray_thumbs.size() != 3 \
			or desk._tray_thumbs.has(rows[0].metadata.capture_id):
		_fail("A draft must neither mask its byte-identical retake nor cache the masked ID as raw.")
		return
	var other_id: String = rows[2].metadata.capture_id
	var other_texture: Texture2D = desk._tray_thumbs[other_id].texture
	var masked_texture: Texture2D = textures.get_child(0).get_node("Image").texture
	var saved_pixels := desk._mask_thumb.get("pixels") as Image
	if not saved_pixels or saved_pixels.get_size() != Vector2i(320, 180) or desk._mask_thumb.has("texture"):
		_fail("Only the small private CPU thumbnail may be retained for draft revisits.")
		return
	for _step in 4:
		_send(desk, KEY_RIGHT)
	_send(desk, KEY_LEFT)
	var current: Texture2D = textures.get_child(0).get_node("Image").texture
	if current == masked_texture or desk._mask_thumb.get("pixels") != saved_pixels \
			or textures.get_child(2).get_node("Image").texture != other_texture \
			or desk._tray_thumbs.has(rows[0].metadata.capture_id) \
			or not _exact_page(desk, rows, desk._mask_draft.bounds):
		_fail("The draft must keep fresh texture ownership and exact memoized pixels.")
		return
	# Replacing a neighbor's verified source with other bytes under the
	# same ID must not serve its old texture, even with a draft active.
	var changed: Dictionary = rows[2].duplicate(true)
	changed.png = rows[5].png
	changed.metadata.png_sha256 = rows[5].metadata.png_sha256
	rows[2] = changed
	_send(desk, KEY_RIGHT)
	_send(desk, KEY_LEFT)
	if textures.get_child(2).get_node("Image").texture == other_texture \
			or not _exact_page(desk, rows, desk._mask_draft.bounds):
		_fail("Unmodified-neighbor caching reused a stale same-ID image.")
		return
	var original_masked: Dictionary = rows[0]
	var substitute: Dictionary = original_masked.duplicate(true)
	substitute.png = rows[5].png
	substitute.metadata.png_sha256 = rows[5].metadata.png_sha256
	rows[0] = substitute
	_send(desk, KEY_RIGHT)
	_send(desk, KEY_LEFT)
	if textures.get_child(0).get_node("Caption").text.contains("MASK DRAFT") \
			or not _exact_page(desk, rows, Rect2i()):
		_fail("Replaced bytes did not invalidate the old derived mask.")
		return
	# A stale declared checksum with replaced actual PNG bytes cannot
	# satisfy the page-local mask proof, even after a cached draft.
	var stale_checksum := original_masked.duplicate(true)
	stale_checksum.png = rows[5].png
	rows[0] = stale_checksum
	_send(desk, KEY_RIGHT)
	_send(desk, KEY_LEFT)
	if textures.get_child(0).get_node("Caption").text.contains("MASK DRAFT") \
			or desk._tray_thumbs.has(rows[0].metadata.capture_id) \
			or not _exact_page(desk, rows, Rect2i()):
		_fail("Actual PNG bytes must still be hashed on a new page.")
		return
	rows[0] = original_masked
	_send(desk, KEY_RIGHT)
	_send(desk, KEY_LEFT)
	if not _exact_page(desk, rows, desk._mask_draft.bounds):
		_fail("Rebinding the exact original should recover its own draft.")
		return
	var current_selection: Array = desk._mask_draft.selected_ids
	desk._mask_draft.selected_ids = []
	_send(desk, KEY_RIGHT)
	_send(desk, KEY_LEFT)
	if textures.get_child(0).get_node("Caption").text.contains("MASK DRAFT") \
			or not _exact_page(desk, rows, Rect2i()):
		_fail("The memo ignored changed selection membership.")
		return
	desk._mask_draft.selected_ids = current_selection
	print("GSA_OTA_MASKED_TRAY_SCOPE_PASS 2")
	desk._mask_draft.copy = "no-longer-this-copy"
	_send(desk, KEY_RIGHT)
	_send(desk, KEY_LEFT)
	if textures.get_child(0).get_node("Caption").text.contains("MASK DRAFT") \
			or desk._tray_thumbs.has(rows[0].metadata.capture_id) \
			or not _exact_page(desk, rows, Rect2i()):
		_fail("A mismatched draft must not resurrect a cached derivative or cache its own source.")
		return
	_send(desk, KEY_K)
	if not desk._tray_thumbs.is_empty() or not desk._mask_thumb.is_empty():
		_fail("Closing the masked tray must release both derived caches.")
		return
	# New four-duplicate fixture: one actual mask, three raw neighbors.
	# The protected SHA and selected IDs still bind only the masked capture.
	var identical: Array = []
	for i in 4:
		var entry: Dictionary = rows[0].duplicate(true)
		entry.metadata.capture_id = "repeat-%d" % i
		identical.append(entry)
	desk._records = identical
	desk._digest = "synthetic-repeat-page"
	desk._mask_draft = {"copy": desk._digest, "capture_id": identical[0].metadata.capture_id,
		"raw_sha": identical[0].metadata.png_sha256, "selected_ids": desk.selected_photo_ids(),
		"bounds": Rect2i(25,20,34,30)}
	desk._open_input_tray()
	if not _exact_page(desk, identical, desk._mask_draft.bounds) or desk._tray_thumbs.size()!=3:
		return _fail("A masked retake page must preserve every raw neighbor")
	if OS.get_processor_count() >= 2 and not OS.has_feature("web"):
		desk._tray_thumbs.clear()
		desk._mask_thumb.clear()
		var checks: Dictionary = {}
		var shared: Dictionary = desk._prepare_tray_page(0, checks)
		if not shared.has_all([0,1,2,3]) or shared[0]==null or shared[1]==null 				or shared[0]==shared[1] or shared[1]!=shared[2] or shared[2]!=shared[3] 				or checks.get(0)!=true:
			return _fail("Only equal PNG+effective mask may share the private decode")
		var unmasked: Image=Image.new()
		if unmasked.load_png_from_buffer(identical[1].png)!=OK:
			return _fail("Synthetic retake PNG could not be decoded")
		var masked: Image=MASK.masked_copy(unmasked, desk._mask_draft.bounds)
		unmasked.resize(320,180,Image.INTERPOLATE_BILINEAR)
		masked.resize(320,180,Image.INTERPOLATE_BILINEAR)
		if shared[0].get_data()!=masked.get_data() or shared[1].get_data()!=unmasked.get_data():
			return _fail("Shared private decode changed exact masked/raw pixels")
		# Reverse the pair's order, reusing a verified original only by
		# its exact bytes. The protected image must retain full dimensions.
		var retained_original: Dictionary = desk._raw_image(identical[0])
		var retained_bytes: PackedByteArray = retained_original.pixels.get_data()
		desk._mask_draft.capture_id = identical[2].metadata.capture_id
		desk._tray_thumbs.clear()
		desk._mask_thumb.clear()
		checks.clear()
		var reversed: Dictionary = desk._prepare_tray_page(0, checks)
		if reversed.size() != 4 or reversed[2] == null or reversed[0] == null \
				or reversed[2] == reversed[0] or reversed[0] != reversed[1] \
				or reversed[0] != reversed[3] or checks.get(2) != true \
				or reversed[2].get_data() != masked.get_data() \
				or reversed[0].get_data() != unmasked.get_data():
			return _fail("Masked/raw derivation must be exact regardless of source order")
		reversed[2].fill(Color.BLACK)
		if reversed[0].get_data() != unmasked.get_data() \
				or retained_original.pixels.get_size() != SRC_SIZE \
				or retained_original.pixels.get_data() != retained_bytes:
			return _fail("A distinct masked thumbnail must not mutate raw or retained pixels")
	_send(desk,KEY_K)
	print("GSA_OTA_MASKED_TRAY_RETAKE_DECODE_PASS 4")
	print("GSA_OTA_TRAY_SHARED_RAW_DERIVATION_PASS 2")
	print("GSA_OTA_PHOTO_TRAY_MASKED_NEIGHBOR_CACHE_PASS")
	print("GSA_OTA_PHOTO_TRAY_EXACT_RETAKES_PASS")
	print("GSA_OTA_PHOTO_TRAY_RAW_REUSE_PASS")
	print("GSA_OTA_PHOTO_TRAY_EXACT_PATTERN_PASS 9")
	print("GSA_OTA_PHOTO_TRAY_CACHE_PASS")
	if one_cpu:
		print("GSA_OTA_PHOTO_TRAY_SINGLE_CPU_PASS")
	quit()


func _exact_page(desk: Node, rows: Array, draft: Rect2i) -> bool:
	var tiles: Control = desk.get_node("InputTray/Tiles")
	for slot in 4:
		var expected := Image.new()
		if expected.load_png_from_buffer(rows[slot].png) != OK:
			return false
		if slot == 0 and draft.has_area():
			expected = MASK.masked_copy(expected, draft)
		expected.resize(320, 180, Image.INTERPOLATE_BILINEAR)
		var texture: Texture2D = tiles.get_child(slot).get_node("Image").texture
		if texture == null:
			return false
		var actual := texture.get_image()
		if actual.get_size() != expected.get_size() or actual.get_format() != expected.get_format() \
				or actual.get_data() != expected.get_data():
			return false
	return true


func _send(desk: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	desk.route_key(event)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)

