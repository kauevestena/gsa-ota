extends ColorRect

const Store := preload("res://campaign/hist_01_evidence_store.gd")
const Readout := preload("res://campaign/hist_01_rgb_readout.gd")

var _slots: Array[int] = []
var _batch := 0
var _photo := 0
var _records: Array = []
var _digest := ""
var _measurement: Dictionary = {}


func open_local() -> bool:
	_slots = Store.slots()
	if _slots.is_empty():
		return false
	_select_batch(_slots.size() - 1)
	show()
	return true


func route_key(event: InputEventKey) -> void:
	if event.physical_keycode in [KEY_O, KEY_ESCAPE]:
		_hide_rgb()
		_records.clear()
		_digest = ""
		$Image.texture = null
		hide()
	elif event.physical_keycode == KEY_I:
		if $RGBPanel.visible:
			_hide_rgb()
		else:
			_show_rgb()
	elif event.keycode == KEY_UP and _batch > 0:
		_select_batch(_batch - 1)
	elif event.keycode == KEY_DOWN and _batch < _slots.size() - 1:
		_select_batch(_batch + 1)
	elif event.keycode == KEY_LEFT and _photo > 0:
		_show_photo(_photo - 1)
	elif event.keycode == KEY_RIGHT and _photo < _records.size() - 1:
		_show_photo(_photo + 1)


func _select_batch(index: int) -> void:
	_hide_rgb()
	_batch = index
	_photo = 0
	var stored := Store.load_slot(_slots[index])
	if stored.status != "verified":
		_records.clear()
		_digest = ""
		$Image.texture = null
		$Batch.text = "Copy %02d · unreadable" % _slots[index]
		$Caption.text = "The copy could not be verified. Its files were left unchanged."
		return
	_records = stored.records
	_digest = stored.digest
	_show_photo(0)


func _show_photo(index: int) -> void:
	_hide_rgb()
	_photo = index
	var entry: Dictionary = _records[index]
	var pixels := Image.new()
	if pixels.load_png_from_buffer(entry.png) != OK:
		$Image.texture = null
		$Caption.text = "The protected photo could not be read."
		return
	$Image.texture = ImageTexture.create_from_image(pixels)
	var metadata: Dictionary = entry.metadata
	$Batch.text = "Copy %02d · %s · photo %d / %d" % [_slots[_batch], _digest.left(10), index + 1, _records.size()]
	var pitch := roundi(rad_to_deg(asin(clampf(metadata.pose.forward_enu[2], -1.0, 1.0))))
	$Caption.text = "Capture %s · %s · %s" % [metadata.capture_id.right(4),
		metadata.intended_frontage, "level" if pitch == 0 else "%+d° up" % pitch]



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
	var stored: Dictionary = _records[_photo]
	var pixels := Image.new()
	if pixels.load_png_from_buffer(stored.png) != OK:
		return
	_measurement = Readout.measure(pixels)
	if _measurement.is_empty():
		return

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
