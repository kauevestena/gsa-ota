extends ColorRect

const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const NO_CORNER := Vector2i(-1, -1)
const MASK_COLOR := Color8(32, 32, 32)

var _source: Image
var _cursor := Vector2i.ZERO
var _first := NO_CORNER
var _applied := false


func begin_preview(entry: Dictionary, raw_texture: Texture2D) -> bool:
	var source := Image.new()
	if entry.metadata.source != "simulation_scene_renderer" \
			or source.load_png_from_buffer(entry.png) != OK or source.get_size() != Sensor.IMAGE_SIZE \
			or source.get_format() not in [Image.FORMAT_RGB8, Image.FORMAT_RGBA8]:
		return false
	_source = source
	_cursor = Sensor.IMAGE_SIZE / 2
	_first = NO_CORNER
	_applied = false
	$Image.texture = raw_texture
	_update_editor()
	show()
	return true


func discard() -> void:
	hide()
	$Image.texture = null
	_source = null


func route_key(event: InputEventKey) -> void:
	if event.physical_keycode in [KEY_M, KEY_ESCAPE]:
		discard()
		return
	if _applied:
		return
	var delta := Vector2i.ZERO
	match event.keycode:
		KEY_LEFT: delta = Vector2i.LEFT
		KEY_RIGHT: delta = Vector2i.RIGHT
		KEY_UP: delta = Vector2i.UP
		KEY_DOWN: delta = Vector2i.DOWN
		KEY_ENTER, KEY_KP_ENTER:
			if _first == NO_CORNER:
				_first = _cursor
			else:
				var bounds := rectangle_between(_source.get_size(), _first, _cursor)
				var masked := _source.duplicate() as Image
				masked.fill_rect(bounds, MASK_COLOR)
				$Image.texture = ImageTexture.create_from_image(masked)
				_applied = true
				$Heading.text = "Draft mask preview · Not saved"
				$Status.text = "Masked pixels: %d–%d, %d–%d (inclusive)" % [
					bounds.position.x, bounds.end.x - 1, bounds.position.y, bounds.end.y - 1]
				$Cursor.hide()
				$Outline.hide()
				return
	_cursor = (_cursor + delta * (1 if event.shift_pressed else 8)).clamp(
		Vector2i.ZERO, Sensor.IMAGE_SIZE - Vector2i.ONE)
	_update_editor()


func _update_editor() -> void:
	$Heading.text = "Choose a mask · Raw simulated photo"
	$Cursor.position = $Image.position + Vector2(_cursor) - Vector2.ONE
	$Cursor.show()
	var step := "Enter: set first corner"
	if _first != NO_CORNER:
		step = "First (%d, %d) · Enter: preview mask" % [_first.x, _first.y]
		var bounds := rectangle_between(Sensor.IMAGE_SIZE, _first, _cursor)
		$Outline.position = $Image.position + Vector2(bounds.position)
		$Outline.size = Vector2(bounds.size)
	$Outline.visible = _first != NO_CORNER
	$Status.text = "Pixel (%d, %d) · %s" % [_cursor.x, _cursor.y, step]


static func rectangle_between(size_px: Vector2i, first: Vector2i, last: Vector2i) -> Rect2i:
	var limit := size_px - Vector2i.ONE
	var low := first.min(last).clamp(Vector2i.ZERO, limit)
	var high := first.max(last).clamp(Vector2i.ZERO, limit)
	return Rect2i(low, high - low + Vector2i.ONE)
