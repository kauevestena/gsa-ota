extends ColorRect

signal revisit_requested(frontage: String, batch_digest: String, capture_id: String)

const Store := preload("res://campaign/hist_01_evidence_store.gd")
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const Readout := preload("res://campaign/hist_01_rgb_readout.gd")

var _slots: Array[int] = []
var _batch := 0
var _photo := 0
var _records: Array = []
var _digest := ""
var _measurement: Dictionary = {}
var _cached_rgb: Dictionary = {}
# Only derived review membership, keyed by the verified batch digest, then
# the immutable capture ID. Neither key is a gallery slot or page number.
var _excluded_by_digest: Dictionary[String, Dictionary] = {}


func open_local() -> bool:
	_excluded_by_digest.clear()
	_slots = Store.slots()
	if _slots.is_empty():
		return false
	_select_batch(_slots.size() - 1)
	show()
	return true


func route_key(event: InputEventKey) -> void:
	if $MaskPreview.visible and event.physical_keycode != KEY_O:
		$MaskPreview.route_key(event)
		return
	if $ReviewStatus.visible and event.physical_keycode != KEY_O:
		_route_review_status(event)
		return
	if event.physical_keycode in [KEY_O, KEY_ESCAPE]:
		$ReviewStatus.hide()
		$MaskPreview.discard()
		_reset_rgb()
		_records.clear()
		_excluded_by_digest.clear()
		_digest = ""
		$Image.texture = null
		hide()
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
			$MaskPreview.begin_preview(_records[_photo], $Image.texture)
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


func _select_batch(index: int) -> void:
	$Title.text = "Protected raw photos · Local evidence"
	_reset_rgb()
	_batch = index
	_photo = 0
	var stored := Store.load_slot(_slots[index])
	if stored.status != "verified":
		_records.clear()
		_digest = ""
		$Image.texture = null
		$Batch.text = "Copy %02d · unreadable" % _slots[index]
		$Caption.text = "Copy unreadable. Files left unchanged."
		_update_selection()
		return
	_records = stored.records
	_digest = stored.digest
	_show_photo(0)


func _show_photo(index: int) -> void:
	$Title.text = "Protected raw photos · Local evidence"
	_reset_rgb()
	_photo = index
	var entry: Dictionary = _records[index]
	var pixels := Image.new()
	if pixels.load_png_from_buffer(entry.png) != OK:
		$Image.texture = null
		$Caption.text = "The protected photo could not be read."
		_update_selection()
		return
	$Image.texture = ImageTexture.create_from_image(pixels)
	var metadata: Dictionary = entry.metadata
	$Batch.text = "Copy %02d · %s · photo %d / %d" % [_slots[_batch], _digest.left(10), index + 1, _records.size()]
	var pitch := roundi(rad_to_deg(asin(clampf(metadata.pose.forward_enu[2], -1.0, 1.0))))
	var yaw := roundi(Sensor.enu_yaw_degrees(metadata.pose.forward_enu))
	var bearing := "" if yaw == 0 else "%d° %s · " % [absi(yaw), "E" if yaw > 0 else "W"]
	$Caption.text = "Capture %s · %s · %s%s" % [metadata.capture_id.right(4),
		metadata.intended_frontage, bearing, "level" if pitch == 0 else "%+d° up" % pitch]
	_update_selection()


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
	_update_selection()


func _update_selection() -> void:
	if _digest.is_empty() or _photo < 0 or _photo >= _records.size() or $Image.texture == null:
		$Selection.text = "Review list unavailable"
		return
	var selected := selected_photo_ids()
	var id: String = _records[_photo].metadata.capture_id
	var status := "included" if id in selected else "excluded"
	$Selection.text = "Review list %d / %d · %s" % [selected.size(), _records.size(), status]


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
		var pixels := Image.new()
		if pixels.load_png_from_buffer(stored.png) != OK:
			return
		_cached_rgb = Readout.measure(pixels)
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
