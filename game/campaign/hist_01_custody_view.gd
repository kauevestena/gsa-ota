extends ColorRect

signal revisit_requested(frontage: String, batch_digest: String, capture_id: String)

const TRAY_PAGE_SIZE := 4
const TRAY_CACHE_LIMIT := TRAY_PAGE_SIZE * 2
const RGB_REVISIT_LIMIT := 4
const RAW_REVISIT_LIMIT := 2
const TRAY_THUMB_SIZE := Vector2i(320, 180)
const Store := preload("res://campaign/hist_01_evidence_store.gd")
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const Mask := preload("res://campaign/hist_01_mask_preview.gd")
const Readout := preload("res://campaign/hist_01_rgb_readout.gd")

var _slots: Array[int] = []
var geometry_preview: Callable
var _decode_memo := Store.GalleryDecodeMemo.new()
var _batch := 0
var _photo := 0
var _records: Array = []
# Retain only the currently displayed verified image in Recon; Office
# additionally has its existing two-entry revisit cache. Mask a detached copy.
var _visible_pixels: Image
var _raw_revisits: Dictionary[String, Dictionary] = {}
var _raw_recent: Array[String] = []
var _digest := ""
var _measurement: Dictionary = {}
var _cached_rgb: Dictionary = {}
# Derived raw readouts only, scoped to the currently verified copy.
var _rgb_by_capture: Dictionary[String, Dictionary] = {}
var _rgb_recent: Array[String] = []
var _from_office := false
var _mask_draft: Dictionary = {}
# At most one derived CPU image for the current tray. It is never a
# raw cache entry or an ImageTexture reused by a different visit.
var _mask_thumb: Dictionary = {}
var _tray_digest := ""
var _tray_sources: Array[Dictionary] = []
var _tray_index := 0
var _tray_page := -1
var _tray_thumbs: Dictionary = {}
var _tray_recent: Array[String] = []
# Only derived review membership, keyed by the verified batch digest, then
# the immutable capture ID. Neither key is a gallery slot or page number.
var _excluded_by_digest: Dictionary[String, Dictionary] = {}


func _ready() -> void:
	$MaskPreview.keep_requested.connect(_keep_mask_draft)


# Keep the prior result in the existing scene-local decode memo, not
# in the archive or the field roll. Only successful validation primes it.
func protect_local(records: Array) -> Dictionary:
	return Store.offload(records, Store.VAULT, _decode_memo)


func open_local(require_verified: bool = false, from_office: bool = false) -> bool:
	_visible_pixels = null
	_clear_raw_revisits()
	_clear_rgb_revisits()
	_clear_mask_draft()
	_from_office = from_office
	_excluded_by_digest.clear()
	_slots = Store.slots()
	if _slots.is_empty():
		return false
	for index in range(_slots.size() - 1, -1, -1):
		_select_batch(index)
		if not require_verified or (not _digest.is_empty() and $Image.texture != null):
			show()
			return true
	return false


func is_static_office_photo() -> bool:
	return _from_office and is_visible_in_tree() and not _digest.is_empty() and $Image.texture != null 		and not $MaskPreview.visible and not $InputTray.visible and not $ReviewStatus.visible and not $RGBPanel.visible


func route_key(event: InputEventKey) -> void:
	if $MaskPreview.visible and event.physical_keycode != KEY_O:
		$MaskPreview.route_key(event)
		return
	if $ReviewStatus.visible and event.physical_keycode != KEY_O:
		_route_review_status(event)
		return
	if $InputTray.visible and event.physical_keycode != KEY_O:
		_route_input_tray(event)
		return
	if event.physical_keycode in [KEY_O, KEY_ESCAPE]:
		_close_input_tray()
		_clear_mask_draft()
		_from_office = false
		$ReviewStatus.hide()
		$MaskPreview.discard()
		_reset_rgb()
		_records.clear()
		_clear_raw_revisits()
		_clear_rgb_revisits()
		_excluded_by_digest.clear()
		_digest = ""
		_visible_pixels = null
		$Image.texture = null
		hide()
	elif event.physical_keycode == KEY_BACKSPACE and _from_office and not $RGBPanel.visible:
		_clear_mask_draft()
	elif event.physical_keycode == KEY_K and not $RGBPanel.visible:
		_open_input_tray()
	elif event.physical_keycode == KEY_B and not $RGBPanel.visible:
		if not _digest.is_empty() and _photo >= 0 and _photo < _records.size() and $Image.texture != null:
			var metadata: Dictionary = _records[_photo].metadata
			revisit_requested.emit(metadata.intended_frontage, _digest, metadata.capture_id)
			$Title.text = "Manual revisit pinned · " + metadata.intended_frontage
	elif event.physical_keycode == KEY_J and not $RGBPanel.visible:
		_refresh_review_status()
		$ReviewStatus.show()
	elif event.physical_keycode == KEY_M and not $RGBPanel.visible:
		if not _digest.is_empty() and _photo >= 0 and _photo < _records.size() and $Image.texture != null:
			$MaskPreview.begin_preview(_records[_photo], $Image.texture, _from_office, _visible_pixels)
	elif event.physical_keycode == KEY_I:
		if $RGBPanel.visible:
			_hide_rgb()
		else:
			_show_rgb()
	elif event.physical_keycode == KEY_S and not $RGBPanel.visible:
		_toggle_selection()
	elif event.keycode == KEY_UP and _batch > 0:
		_select_batch(_batch - 1)
	elif event.keycode == KEY_DOWN and _batch < _slots.size() - 1:
		_select_batch(_batch + 1)
	elif event.keycode == KEY_LEFT and _photo > 0:
		_show_photo(_photo - 1)
	elif event.keycode == KEY_RIGHT and _photo < _records.size() - 1:
		_show_photo(_photo + 1)


func _keep_mask_draft(bounds: Rect2i) -> void:
	var permitted := false
	if _from_office and not _digest.is_empty() and _photo >= 0 and _photo < _records.size() \
			and bounds.has_area() and Rect2i(Vector2i.ZERO, Sensor.IMAGE_SIZE).encloses(bounds):
		var entry: Dictionary = _records[_photo]
		var selected := selected_photo_ids()
		var id: String = entry.metadata.capture_id
		var raw_hash := _png_sha(entry.png)
		if id in selected and not raw_hash.is_empty() and raw_hash == entry.metadata.png_sha256:
			_mask_thumb.clear()
			_mask_draft = {"copy": _digest, "capture_id": id, "raw_sha": raw_hash,
				"selected_ids": selected, "bounds": bounds}
			$DraftMarker.show()
			permitted = true
	$MaskPreview.keep_feedback(permitted)


func _clear_mask_draft() -> void:
	_mask_thumb.clear()
	_mask_draft.clear()
	$DraftMarker.hide()


func _mask_applies(entry: Dictionary) -> bool:
	return _from_office and not _mask_draft.is_empty() and _mask_draft.copy == _digest \
		and entry.metadata.capture_id == _mask_draft.capture_id \
		and entry.metadata.png_sha256 == _mask_draft.raw_sha and _png_sha(entry.png) == _mask_draft.raw_sha \
		and selected_photo_ids() == _mask_draft.selected_ids


func _png_sha(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new()
	if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(bytes) != OK:
		return ""
	return digest.finish().hex_encode()


func _open_input_tray() -> void:
	_close_input_tray()
	if _digest.is_empty() or $Image.texture == null:
		$InputTray/Source.text = "No checksum-verified photo selection is available."
	else:
		_tray_digest = _digest
		var selected := selected_photo_ids()
		for index in _records.size():
			var capture_id: String = _records[index].metadata.capture_id
			if capture_id in selected:
				_tray_sources.append({"index": index, "capture_id": capture_id})
		$InputTray/Source.text = "Copy %s · %d selected raw inputs · Not a processed product" % [
			_tray_digest.left(10), _tray_sources.size()]
	$InputTray.show()
	_render_input_page()


func _close_input_tray() -> void:
	_mask_thumb.clear()
	$InputTray.hide()
	_tray_sources.clear()
	_tray_digest = ""
	_tray_index = 0
	_tray_page = -1
	_tray_thumbs.clear()
	_tray_recent.clear()
	for tile: Control in $InputTray/Tiles.get_children():
		tile.get_node("Image").texture = null
		tile.hide()


func _route_input_tray(event: InputEventKey) -> void:
	if event.physical_keycode in [KEY_K, KEY_ESCAPE]:
		_close_input_tray()
		return
	if _tray_sources.is_empty():
		return
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		var pick := _tray_sources[_tray_index]
		var tile: Control = $InputTray/Tiles.get_child(_tray_index % TRAY_PAGE_SIZE)
		if tile.get_node("Image").texture == null or not _tray_source_matches(pick):
			return
		_close_input_tray()
		_show_photo(pick.index)
		return
	var step := 0
	match event.keycode:
		KEY_LEFT: step = -1
		KEY_RIGHT: step = 1
		KEY_UP: step = -2
		KEY_DOWN: step = 2
	if step != 0:
		_tray_index = clampi(_tray_index + step, 0, _tray_sources.size() - 1)
		_render_input_page()


func _tray_source_matches(pick: Dictionary) -> bool:
	return not _tray_digest.is_empty() and _digest == _tray_digest \
		and pick.index >= 0 and pick.index < _records.size() \
		and _records[pick.index].metadata.capture_id == pick.capture_id


func _render_input_page() -> void:
	var page_label: Label = $InputTray/Page
	if _tray_sources.is_empty():
		page_label.text = "No selected photos." if not _tray_digest.is_empty() else "Raw input tray unavailable."
		return
	@warning_ignore("integer_division")
	var page := _tray_index / TRAY_PAGE_SIZE
	var pages := ceili(float(_tray_sources.size()) / TRAY_PAGE_SIZE)
	if page != _tray_page:
		_tray_page = page
		var checked_masks := {}
		var prepared := _prepare_tray_page(page, checked_masks)
		for slot in TRAY_PAGE_SIZE:
			var tile: Control = $InputTray/Tiles.get_child(slot)
			var image: TextureRect = tile.get_node("Image")
			image.texture = null
			var index := page * TRAY_PAGE_SIZE + slot
			tile.visible = index < _tray_sources.size()
			if not tile.visible:
				continue
			var pick := _tray_sources[index]
			var caption: Label = tile.get_node("Caption")
			if not _tray_source_matches(pick):
				caption.text = "#%s · Unavailable" % pick.capture_id.right(4)
				continue
			var entry: Dictionary = _records[pick.index]
			var using_draft: bool = checked_masks[slot] if checked_masks.has(slot) else _mask_applies(entry)
			image.texture = _tray_thumbnail(entry, using_draft, prepared.get(slot), prepared.has(slot))
			if image.texture == null:
				caption.text = "#%s · Unavailable" % pick.capture_id.right(4)
				continue
			caption.text = "#%s · %s intended%s" % [pick.capture_id.right(4),
				entry.metadata.intended_frontage, " · MASK DRAFT" if using_draft else ""]
	for slot in TRAY_PAGE_SIZE:
		$InputTray/Tiles.get_child(slot).get_node("Focus").visible = slot == _tray_index % TRAY_PAGE_SIZE
	page_label.text = "Input %d of %d · Page %d of %d" % [_tray_index + 1, _tray_sources.size(), page + 1, pages]


# Workers build only private CPU-side Images from immutable byte snapshots.
# Keep ordered LRU and texture uploads on the main thread.
func _prepare_tray_page(page: int, checked_masks: Dictionary = {}) -> Dictionary:
	if _tray_sources.size() - page * TRAY_PAGE_SIZE < 2 or OS.has_feature("web") \
			or OS.get_processor_count() < 2 or not Thread.is_main_thread():
		return {}
	var slots: Array[int] = []
	var sources: Array[PackedByteArray] = []
	var masks: Array[Rect2i] = []
	var entries: Array[Dictionary] = []
	var decode_indices: Array[int] = []
	for slot in TRAY_PAGE_SIZE:
		var index := page * TRAY_PAGE_SIZE + slot
		if index >= _tray_sources.size():
			break
		var pick := _tray_sources[index]
		if not _tray_source_matches(pick):
			continue
		var entry: Dictionary = _records[pick.index]
		var png: PackedByteArray = entry.png
		if png.is_empty():
			continue
		var cached: Dictionary = _tray_thumbs.get(pick.capture_id, {})
		var cacheable := _tray_raw_cacheable(entry)
		if cacheable and cached.get("png") == png:
			continue
		# One exact proof per matching entry and synchronous page render.
		# It never survives a page render, selection/copy switch or mutation.
		var using_draft := not cacheable and _mask_applies(entry)
		if not cacheable:
			checked_masks[slot] = using_draft
		if using_draft and _matching_mask_thumb(entry):
			continue
		slots.append(slot)
		# Fixed camera retakes can have byte-identical PNGs. The exact
		# page-local mask proof above remains per capture ID. Share only
		# identical input bytes AND identical effective mask bounds;
		# a verified masked source can never alias an unmodified retake.
		var same := sources.find(png) if _mask_draft.is_empty() else -1
		if not _mask_draft.is_empty():
			var effective_mask: Rect2i = _mask_draft.bounds if using_draft else Rect2i()
			for prior in sources.size():
				if masks[prior] == effective_mask and sources[prior] == png:
					same = prior
					break
		if same < 0:
			same = sources.size()
			sources.append(png)
			entries.append(entry)
			masks.append(_mask_draft.bounds if using_draft else Rect2i())
		decode_indices.append(same)
	if slots.size() < 2:
		return {}
	var originals: Array[Image] = []
	for entry in entries:
		originals.append(_thumbnail_original(entry))
	var decoded: Array[Image] = []
	decoded.resize(sources.size())
	var task := func(index: int) -> void:
		decoded[index] = _decode_thumbnail(sources[index], masks[index], originals[index])
	if sources.size() == 1:
		task.call(0)
	elif not Store._can_split_gallery_decode():
		# A process confined to one allowed CPU cannot overlap thumbnail
		# work; avoid scheduling two workers on that same CPU.
		var complete := {}
		for index in sources.size():
			if complete.has(index):
				continue
			var pair := -1
			if not _mask_draft.is_empty():
				for other in range(index + 1, sources.size()):
					if not complete.has(other) and masks[index].has_area() != masks[other].has_area() \
							and sources[index] == sources[other]:
						pair = other
						break
			if pair < 0:
				task.call(index)
				continue
			var masked := index if masks[index].has_area() else pair
			var raw := pair if masked == index else index
			var original := originals[raw] if originals[raw] != null else originals[masked]
			if original == null:
				original = Image.new()
				if original.load_png_from_buffer(sources[raw]) != OK:
					complete[pair] = true
					continue
			# Derive the masked copy before modifying the private raw image.
			# No stored/cache-owned image is modified, and the two outputs
			# remain separate even for byte-identical capture IDs.
			decoded[masked] = _decode_thumbnail(sources[masked], masks[masked], original)
			decoded[raw] = _decode_thumbnail(sources[raw], Rect2i(), original)
			complete[pair] = true
	elif sources.size() >= 3 and _mask_draft.is_empty():
		# Split independent raw decodes between the caller and one worker.
		# The verified raw images are only accessed through detached copies.
		# Keep ordering, texture creation and the cache on the caller.
		var odd_slots := func() -> void:
			for index in range(1, sources.size(), 2):
				task.call(index)
		var job := WorkerThreadPool.add_task(odd_slots)
		for index in range(0, sources.size(), 2):
			task.call(index)
		WorkerThreadPool.wait_for_task_completion(job)
	else:
		var job := WorkerThreadPool.add_group_task(task, sources.size(), 2)
		WorkerThreadPool.wait_for_group_task_completion(job)
	var prepared := {}
	for i in slots.size():
		prepared[slots[i]] = decoded[decode_indices[i]]
	return prepared


func _tray_raw_cacheable(entry: Dictionary) -> bool:
	# The mask applies to one immutable capture ID. Keep that slot off the
	# raw cache even if digest/selection validation later rejects its draft.
	# Other selected, verified photo IDs still use their own unmodified tiles.
	return _mask_draft.is_empty() or entry.metadata.capture_id != _mask_draft.capture_id


func _thumbnail_original(entry: Dictionary) -> Image:
	if not _from_office:
		# Recon retains only the currently displayed verified image. A detached
		# copy can feed its single selected tray thumbnail without a second
		# PNG decode. Leave the parallel multi-input path exactly as before.
		if _tray_sources.size() == 1 and _visible_pixels != null and not _digest.is_empty() \
				and _photo >= 0 and _photo < _records.size():
			var displayed: Dictionary = _records[_photo]
			if displayed.metadata.capture_id == entry.metadata.capture_id and displayed.png == entry.png:
				return _visible_pixels.duplicate() as Image
		return null
	var cached := _raw_revisits.get(entry.metadata.capture_id, {}) as Dictionary
	if cached.is_empty() or cached.png != entry.png:
		return null
	# Never resize, mask or hand a cache-owned Image to a worker.
	return cached.pixels.duplicate() as Image


static func _decode_thumbnail(png: PackedByteArray, mask: Rect2i, pixels: Image = null) -> Image:
	if pixels == null:
		pixels = Image.new()
		if pixels.load_png_from_buffer(png) != OK:
			return null
	if mask.has_area():
		pixels = Mask.masked_copy(pixels, mask)
	pixels.resize(TRAY_THUMB_SIZE.x, TRAY_THUMB_SIZE.y, Image.INTERPOLATE_BILINEAR)
	return pixels


# This does not replace _mask_applies: callers still check the verified
# copy, PNG checksum and membership before consulting the derived CPU pixels.
func _matching_mask_thumb(entry: Dictionary) -> bool:
	return not _mask_thumb.is_empty() and _mask_thumb.png == entry.png \
		and _mask_thumb.copy == _digest and _mask_thumb.capture_id == entry.metadata.capture_id \
		and _mask_thumb.bounds == _mask_draft.bounds


func _tray_thumbnail(entry: Dictionary, using_draft: bool, prepared: Image,
		prepared_here: bool) -> Texture2D:
	var png: PackedByteArray = entry.png
	if png.is_empty():
		return null
	var capture_id: String = entry.metadata.capture_id
	if using_draft and _matching_mask_thumb(entry):
		return ImageTexture.create_from_image(_mask_thumb.pixels)
	# Only unmodified thumbnails, inside one verified tray session.
	# Match the raw bytes as well as capture ID; never reuse a draft.
	var cacheable := not using_draft and _tray_raw_cacheable(entry)
	if cacheable and _tray_thumbs.has(capture_id):
		var cached: Dictionary = _tray_thumbs[capture_id]
		if cached.png == png:
			_tray_recent.erase(capture_id)
			_tray_recent.append(capture_id)
			return cached.texture
		_tray_thumbs.erase(capture_id)
		_tray_recent.erase(capture_id)
	var pixels := prepared if prepared_here else _decode_thumbnail(png,
		_mask_draft.bounds if using_draft else Rect2i(), _thumbnail_original(entry))
	if pixels == null:
		return null
	var texture := ImageTexture.create_from_image(pixels)
	if using_draft:
		_mask_thumb = {"png": png, "copy": _digest, "capture_id": capture_id,
			"bounds": _mask_draft.bounds, "pixels": pixels}
	if cacheable:
		if _tray_recent.size() >= TRAY_CACHE_LIMIT:
			_tray_thumbs.erase(_tray_recent.pop_front())
		_tray_thumbs[capture_id] = {"png": png, "texture": texture}
		_tray_recent.append(capture_id)
	return texture


func _route_review_status(event: InputEventKey) -> void:
	if event.physical_keycode in [KEY_J, KEY_ESCAPE]:
		$ReviewStatus.hide()
		return
	if event.keycode == KEY_UP and _batch > 0:
		_select_batch(_batch - 1)
	elif event.keycode == KEY_DOWN and _batch < _slots.size() - 1:
		_select_batch(_batch + 1)
	else:
		return
	_refresh_review_status()


func _refresh_review_status() -> void:
	var source: Label = $ReviewStatus/Source
	var scope: Label = $ReviewStatus/Scope
	var digest: Label = $ReviewStatus/Digest
	var geometry: Label = $ReviewStatus/Geometry
	geometry.text = ""
	$ReviewStatus/Unseen.text = ""
	$ReviewStatus/Unframed.text = ""
	if _digest.is_empty() or $Image.texture == null:
		source.text = "Copy %02d · Unreadable" % _slots[_batch]
		digest.text = ""
		scope.text = "No verified selection is available for this copy."
		return
	source.text = "Copy %02d · Local bytes checksum-verified" % _slots[_batch]
	digest.text = "SHA-256: " + _digest
	var selected := selected_photo_ids()
	scope.text = "Selected photos: %d of %d" % [selected.size(), _records.size()]
	if selected.is_empty():
		scope.text += " · No photos selected"
	var obstructed := 0
	for entry: Dictionary in _records:
		if entry.metadata.capture_id in selected and Sensor.lens_fraction(entry.metadata) > 0.2:
			obstructed += 1
	if obstructed > 0:
		scope.text += " · %d lens >20%% (retake)" % obstructed
	if _from_office and geometry_preview.is_valid():
		var metadata: Array[Dictionary] = []
		for entry: Dictionary in _records:
			if entry.metadata.capture_id in selected:
				metadata.append(entry.metadata.duplicate(true))
		var preview: Dictionary = geometry_preview.call(_digest, metadata)
		if preview.is_empty():
			geometry.text = "Geometry preview unavailable for this selection."
		else:
			geometry.text = "Geometry only: visible facades %d · candidate cells %d" % [
				preview.facades, preview.cells]
			$ReviewStatus/Unseen.text = "Not visible in this selection: " + preview.unseen
			$ReviewStatus/Unframed.text = "Visible but no complete cells: " + preview.visible_without_cells


func _select_batch(index: int) -> void:
	_clear_raw_revisits()
	_clear_rgb_revisits()
	_clear_mask_draft()
	$Title.text = "Protected raw photos · Local evidence"
	_reset_rgb()
	_batch = index
	_photo = 0
	var stored := Store.load_slot(_slots[index], Store.VAULT, true, _decode_memo)
	if stored.status != "verified":
		_decode_memo.clear()
		_records.clear()
		_digest = ""
		_visible_pixels = null
		$Image.texture = null
		$Batch.text = "Copy %02d · unreadable" % _slots[index]
		$Caption.text = "Copy unreadable. Files left unchanged."
		_update_selection()
		return
	_records = stored.records
	_digest = stored.digest
	_show_photo(0, stored.first_image)


func _show_photo(index: int, verified_pixels: Image = null) -> void:
	_visible_pixels = null
	$Title.text = "Protected raw photos · Local evidence"
	_reset_rgb()
	_photo = index
	var entry: Dictionary = _records[index]
	var image := _raw_image(entry, verified_pixels)
	if image.is_empty():
		$Image.texture = null
		$Caption.text = "The protected photo could not be read."
		_update_selection()
		return
	$Image.texture = image.texture
	# The displayed texture was just made from these verified source pixels.
	# Keep one source image for RGB and temporary masking in either view.
	_visible_pixels = image.pixels
	var metadata: Dictionary = entry.metadata
	var lens := Sensor.lens_fraction(metadata)
	if lens > 0.2:
		$Title.text = "Protected raw photos · Lens %.0f%% (>20%%: retake)" % (100.0 * lens)
	$Batch.text = "Copy %02d · %s · photo %d / %d" % [_slots[_batch], _digest.left(10), index + 1, _records.size()]
	var pitch := roundi(rad_to_deg(asin(clampf(metadata.pose.forward_enu[2], -1.0, 1.0))))
	var yaw := roundi(Sensor.enu_yaw_degrees(metadata.pose.forward_enu))
	var bearing := "" if yaw == 0 else "%d° %s · " % [absi(yaw), "E" if yaw > 0 else "W"]
	$Caption.text = "Capture %s · %s · %s%s" % [metadata.capture_id.right(4),
		metadata.intended_frontage, bearing, "level" if pitch == 0 else "%+d° up" % pitch]
	_update_selection()


func _raw_image(entry: Dictionary, verified_pixels: Image = null) -> Dictionary:
	var id: String = entry.metadata.capture_id
	if _from_office and _raw_revisits.has(id):
		var cached: Dictionary = _raw_revisits[id]
		if cached.png == entry.png:
			_raw_recent.erase(id)
			_raw_recent.append(id)
			return cached
		_raw_revisits.erase(id)
		_raw_recent.erase(id)
	var result := {}
	if _from_office:
		# Exact retakes can share the immutable decoded image/texture
		# within this verified Office copy, but each ID retains its own
		# cache key; masks always operate on a detached copy of the image.
		for prior_id in _raw_recent:
			var prior: Dictionary = _raw_revisits[prior_id]
			if prior.png == entry.png:
				result = {"texture": prior.texture, "pixels": prior.pixels}
				break
	if result.is_empty():
		var pixels := verified_pixels
		if pixels == null:
			pixels = Image.new()
			if pixels.load_png_from_buffer(entry.png) != OK:
				return {}
		result = {"texture": ImageTexture.create_from_image(pixels), "pixels": pixels}
	if _from_office:
		if _raw_recent.size() >= RAW_REVISIT_LIMIT:
			_raw_revisits.erase(_raw_recent.pop_front())
		result.png = entry.png
		_raw_revisits[id] = result
		_raw_recent.append(id)
	return result


func _clear_raw_revisits() -> void:
	_raw_revisits.clear()
	_raw_recent.clear()


func selected_photo_ids() -> Array[String]:
	var selected: Array[String] = []
	if _digest.is_empty() or $Image.texture == null:
		return selected
	var excluded: Dictionary = _excluded_by_digest.get(_digest, {})
	# Custody verifies each capture ID is unique in the copy.
	for entry: Dictionary in _records:
		var id: String = entry.metadata.capture_id
		if not excluded.has(id):
			selected.append(id)
	return selected


func _toggle_selection() -> void:
	if _digest.is_empty() or _photo < 0 or _photo >= _records.size() or $Image.texture == null:
		return
	var id: String = _records[_photo].metadata.capture_id
	var excluded: Dictionary = _excluded_by_digest.get(_digest, {})
	if excluded.has(id):
		excluded.erase(id)
	else:
		excluded[id] = true
	_excluded_by_digest[_digest] = excluded
	_clear_mask_draft()
	_update_selection()


func _update_selection() -> void:
	if _digest.is_empty() or _photo < 0 or _photo >= _records.size() or $Image.texture == null:
		$Selection.text = "Review list unavailable"
		return
	var selected := selected_photo_ids()
	var id: String = _records[_photo].metadata.capture_id
	var status := "included" if id in selected else "excluded"
	$Selection.text = "Review list %d / %d · %s" % [selected.size(), _records.size(), status]


func _clear_rgb_revisits() -> void:
	_rgb_by_capture.clear()
	_rgb_recent.clear()


func _reset_rgb() -> void:
	_cached_rgb = {}
	_hide_rgb()


func _hide_rgb() -> void:
	_measurement = {}
	$RGBPanel.hide()
	$Image.show()


func _show_rgb() -> void:
	_measurement = {}
	$Image.hide()
	$RGBPanel.show()
	var summary: Label = $RGBPanel/Readout
	summary.text = "RGB readout unavailable. No verified opaque RGB image is open."
	if _photo < 0 or _photo >= _records.size():
		return
	if _cached_rgb.is_empty():
		var stored: Dictionary = _records[_photo]
		var metadata: Dictionary = stored.metadata
		# Pixel reductions are content-only. Within this verified copy,
		# different capture IDs may carry the exact same PNG. Keep their
		# provenance and selection separate; match actual bytes as well
		# as the declared checksum before reusing a derived result.
		var key: String = metadata.png_sha256
		var cached: Dictionary = _rgb_by_capture.get(key, {})
		if not _digest.is_empty() and not cached.is_empty() and cached.png == stored.png:
			_rgb_recent.erase(key)
			_rgb_recent.append(key)
			_cached_rgb = cached.measurement
		else:
			# The gallery already holds the current verified raw image for
			# previews. Reading its bytes does not alter it or use a mask draft.
			var pixels := _visible_pixels
			if pixels == null:
				pixels = Image.new()
				if pixels.load_png_from_buffer(stored.png) != OK:
					return
			_cached_rgb = Readout.measure(pixels)
			if not _digest.is_empty() and not _cached_rgb.is_empty():
				# A mismatched byte entry never survives under the same key.
				_rgb_recent.erase(key)
				if _rgb_recent.size() >= RGB_REVISIT_LIMIT:
					_rgb_by_capture.erase(_rgb_recent.pop_front())
				_rgb_by_capture[key] = {"png": stored.png, "measurement": _cached_rgb}
				_rgb_recent.append(key)
	if _cached_rgb.is_empty():
		return
	_measurement = _cached_rgb

	var lo: Array = _measurement.minimum_rgb8
	var hi: Array = _measurement.maximum_rgb8
	summary.text = "\n\n".join([
		"%d source pixels · encoded RGB8 values" % _measurement.pixels,
		"Channel ranges:   R %d–%d    G %d–%d    B %d–%d" % [lo[0], hi[0], lo[1], hi[1], lo[2], hi[2]],
		"RGB (0, 0, 0): %d pixels   ·   RGB (255, 255, 255): %d pixels" % [
			_measurement.all_channels_zero, _measurement.all_channels_255],
		"Any channel at 255: %d pixels" % _measurement.any_channel_255,
		"All RGB triplets identical." if _measurement.uniform_codes else "RGB values vary across this frame.",
		"These are pixel codes, not exposure, clipping or a photo-quality result.",
	])

