extends RefCounted
## Session-only capture order. Never evict, replace, or deliver observations.

const RawImage := preload("res://campaign/hist_01_raw_image.gd")
const MAX_CAPTURES := 64
const MAX_PNG_BYTES := 24 * 1024 * 1024

var _records: Array[RefCounted] = []
var _recent_encoding := RawImage.RecentEncoding.new()
var _png_bytes := 0
var _started_usec := Time.get_ticks_usec()


static func fits(count: int, bytes_used: int, added_bytes: int) -> bool:
	return count < MAX_CAPTURES and bytes_used < MAX_PNG_BYTES \
		and added_bytes >= 0 and added_bytes <= MAX_PNG_BYTES - bytes_used


func can_begin_capture() -> bool:
	return fits(_records.size(), _png_bytes, 0)


func capture_count() -> int:
	return _records.size()


func append_render(image: Image, pose: Transform3D, frontage: String, trigger: int, environment: Dictionary = {}) -> String:
	if not can_begin_capture():
		return "full"
	var id := "hist01-capture-%04d" % (_records.size() + 1)
	var observation := RawImage.from_render(image, pose, frontage, trigger, id, _started_usec, _recent_encoding, environment)
	if observation == null:
		return "unavailable"
	var added: int = observation.png_size()
	if not fits(_records.size(), _png_bytes, added):
		return "full"
	_records.append(observation)
	_png_bytes += added
	return "captured"


func snapshot_at(index: int) -> Dictionary:
	return {} if not _valid_index(index) else _records[index].snapshot()


func metadata_at(index: int) -> Dictionary:
	return {} if not _valid_index(index) else _records[index].metadata()


func capture_id_at(index: int) -> String:
	return _records[index].capture_id() if _valid_index(index) else ""


func image_at(index: int) -> Image:
	return null if not _valid_index(index) else _records[index].decoded_image(_recent_encoding)

func same_encoding(first: int, second: int) -> bool:
	return _valid_index(first) and _valid_index(second) and _records[first].same_png(_records[second])



func _valid_index(index: int) -> bool:
	return index >= 0 and index < _records.size()
