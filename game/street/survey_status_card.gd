extends Panel
## Keep each unchanged status line shaped across captures and QC requests.
## This is a native HUD only: job state, input handling and science stay in StreetSurvey.

const FONT_SIZE := 15
const TEXT_COLOR := Color("#eee8d8")
const LEFT := 16.0
const BASE := -12.0
const PAD_H := 10.0
const PAD_T := 6.0
const PAD_B := 8.0
const LINE_LIMIT := 4

var text := ""
var _plate := StyleBoxFlat.new()
var _empty_plate := StyleBoxEmpty.new()
var _lines: Array[Label] = []
var _fallback: Label
var _layout_pending := false


func _ready() -> void:
	name = "StreetSurveyStatus"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.bg_color = Color("#161c1be8")
	_plate.border_color = Color("#b19457")
	_plate.border_width_top = 2
	_plate.content_margin_left = PAD_H
	_plate.content_margin_right = PAD_H
	_plate.content_margin_top = PAD_T
	_plate.content_margin_bottom = PAD_B
	add_theme_stylebox_override("panel", _plate)
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	for i in LINE_LIMIT:
		var line := _make_label(StyleBoxEmpty.new())
		line.visible = false
		add_child(line)
		_lines.append(line)


func show_status(message: String) -> void:
	if message == text:
		return
	text = message
	_layout_status()


func _notification(what: int) -> void:
	if what != NOTIFICATION_THEME_CHANGED and what != NOTIFICATION_LAYOUT_DIRECTION_CHANGED:
		return
	if not is_node_ready() or text.is_empty() or _layout_pending:
		return
	_layout_pending = true
	_layout_status.call_deferred()


func _layout_status() -> void:
	_layout_pending = false
	var parts := text.split("\n")
	# A different layout direction or extended translations can still use
	# the original single Label layout rather than a hand-composed paragraph.
	if is_layout_rtl() or parts.size() > LINE_LIMIT or parts.has(""):
		_show_undivided(text)
		return
	if _fallback != null and _fallback.visible:
		_fallback.visible = false
		add_theme_stylebox_override("panel", _plate)
	var width := 0.0
	var bottom := PAD_T
	var spacing := _lines[0].get_theme_constant("line_spacing") + _lines[0].get_theme_constant("paragraph_spacing")
	for i in _lines.size():
		var line := _lines[i]
		line.visible = i < parts.size()
		if not line.visible:
			continue
		if line.text != parts[i]:
			line.text = parts[i]
		var measured := line.get_combined_minimum_size()
		line.size = measured
		line.position = Vector2(PAD_H, bottom)
		width = maxf(width, measured.x)
		bottom += measured.y
		if i + 1 < parts.size():
			bottom += spacing
	_fit(Vector2(width + 2.0 * PAD_H, bottom + PAD_B))


func _show_undivided(message: String) -> void:
	for line in _lines:
		line.hide()
	if _fallback == null:
		_fallback = _make_label(_plate)
		add_child(_fallback)
	if not _fallback.visible or get_theme_stylebox("panel") != _empty_plate:
		add_theme_stylebox_override("panel", _empty_plate)
	_fallback.show()
	_fallback.text = message
	_fallback.size = _fallback.get_combined_minimum_size()
	_fit(_fallback.size)


func _make_label(style: StyleBox) -> Label:
	var line := Label.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_size_override("font_size", FONT_SIZE)
	line.add_theme_color_override("font_color", TEXT_COLOR)
	line.add_theme_stylebox_override("normal", style)
	return line


func _fit(card_size: Vector2) -> void:
	offset_left = LEFT
	offset_right = LEFT + card_size.x
	offset_top = BASE - card_size.y
	offset_bottom = BASE
