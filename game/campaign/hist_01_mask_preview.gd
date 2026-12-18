extends ColorRect

signal keep_requested(bounds: Rect2i)

const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const NO_CORNER := Vector2i(-1, -1)
const BASIC_CONTROLS := "Arrows: move by 8 px   Shift + arrows: 1 px   M/Esc: original   O: cart"
const BASIC_LIMITS := "Temporary preview only. Original unchanged. No privacy check or export."
const MASK_COLOR := Color8(32, 32, 32)

var _source: Image
var _cursor := Vector2i.ZERO
var _first := NO_CORNER
var _applied := false
var _allow_keep := false
var _applied_bounds := Rect2i()


func begin_preview(entry: Dictionary, raw_texture: Texture2D, allow_keep: bool = false,
		displayed_pixels: Image = null) -> bool:
	if entry.metadata.source != "simulation_scene_renderer":
		return false
	var source := displayed_pixels
	if source == null:
		source = Image.new()
		if source.load_png_from_buffer(entry.png) != OK:
			return false
	if source.get_size() != Sensor.IMAGE_SIZE or source.get_format() not in [Image.FORMAT_RGB8, Image.FORMAT_RGBA8]:
		return false
	_source = source
	_cursor = Sensor.IMAGE_SIZE / 2
	_first = NO_CORNER
	_applied = false
	_allow_keep = allow_keep
	_applied_bounds = Rect2i()
	$Footer.text = BASIC_CONTROLS + "\n" + BASIC_LIMITS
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
		if _allow_keep and event.physical_keycode == KEY_V:
			keep_requested.emit(_applied_bounds)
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
				$Image.texture = ImageTexture.create_from_image(masked_copy(_source, bounds))
				_applied_bounds = bounds
				_applied = true
				if _allow_keep:
					$Footer.text = "V: keep for this Office review   M/Esc: original   O: cart\n" + BASIC_LIMITS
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


func keep_feedback(accepted: bool) -> void:
	var action := "Kept in this Office review. K in the gallery shows the draft thumbnail." if accepted \
		else "Draft not kept. Include the photo in the current review first."
	$Footer.text = action + "\nM/Esc: original   O: cart · " + BASIC_LIMITS


static func masked_copy(source: Image, bounds: Rect2i) -> Image:
	var masked := source.duplicate() as Image
	masked.fill_rect(bounds, MASK_COLOR)
	return masked


static func rectangle_between(size_px: Vector2i, first: Vector2i, last: Vector2i) -> Rect2i:
	var limit := size_px - Vector2i.ONE
	var low := first.min(last).clamp(Vector2i.ZERO, limit)
	var high := first.max(last).clamp(Vector2i.ZERO, limit)
	return Rect2i(low, high - low + Vector2i.ONE)
