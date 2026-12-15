extends ColorRect

const Store := preload("res://campaign/hist_01_evidence_store.gd")

var _slots: Array[int] = []
var _batch := 0
var _photo := 0
var _records: Array = []
var _digest := ""


func open_local() -> bool:
	_slots = Store.slots()
	if _slots.is_empty():
		return false
	_select_batch(_slots.size() - 1)
	show()
	return true


func route_key(event: InputEventKey) -> void:
	if event.physical_keycode in [KEY_O, KEY_ESCAPE]:
		_records.clear()
		_digest = ""
		$Image.texture = null
		hide()
	elif event.keycode == KEY_UP and _batch > 0:
		_select_batch(_batch - 1)
	elif event.keycode == KEY_DOWN and _batch < _slots.size() - 1:
		_select_batch(_batch + 1)
	elif event.keycode == KEY_LEFT and _photo > 0:
		_show_photo(_photo - 1)
	elif event.keycode == KEY_RIGHT and _photo < _records.size() - 1:
		_show_photo(_photo + 1)


func _select_batch(index: int) -> void:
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
