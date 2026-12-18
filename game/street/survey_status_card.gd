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


class CoverageLine extends Label:
	# Only the built-in left-to-right coverage row uses this cache.
	# Keep the glyphs returned by TextServer, not guessed character widths.
	const PIECE_LIMIT := 64
	const ROW := "^A [■□]{4}  B [■□]{4}  C [■□]{4}  ·  [0-9]{1,2}/12 m²  ·  RMSE (—|[0-9]+[.][0-9]{3} m)  ·  (0|400) Coords$"
	# Only the stock, current theme font may seed a fresh card. Keep at
	# most one complete first-row shape, not per-save or per-scene history.
	static var _resume_seed_font: Font
	static var _resume_seed_row := ""
	static var _resume_seed: Dictionary = {}
	static var _resume_seed_context: Array = []
	static var _resume_seed_rids: Array[RID] = []
	var _grammar: RegEx
	var _pieces: Dictionary = {}
	var _active: Array[Array] = []
	var _ascent := 0.0
	var _font: Font
	var _last_row := ""
	var _measured := Vector2.ZERO

	func set_row(message: String, source: Label) -> Vector2:
		var font := source.get_theme_font("font")
		# A screen reader, customized font, outline or shadow uses
		# the existing Label, including its original static text value.
		if DisplayServer.accessibility_screen_reader_active() > 0 \
				or font != ThemeDB.get_default_theme().get_font("font", "Label") \
				or source.get_theme_font_size("font_size") != FONT_SIZE \
				or source.get_theme_constant("outline_size") != 0 \
				or source.get_theme_color("font_shadow_color").a != 0.0:
			return Vector2.ZERO
		if _font != font:
			reset()
			_font = font
		if message == _last_row:
			return _measured
		if message.length() > 128:
			return Vector2.ZERO
		if _grammar == null:
			_grammar = RegEx.create_from_string(ROW)
		if _grammar.search(message) == null:
			return Vector2.ZERO
		var parts: Array[String] = [message.substr(0, 8), message.substr(8, 8),
			message.substr(16, 6), message.substr(22)]
		var server := TextServerManager.get_primary_interface()
		if _pieces.is_empty() and _seed_is_current(message, font, server):
			_pieces = _resume_seed.duplicate()
		if _pieces.is_empty():
			# Shape the first complete row once, just as the Label did.
			# Seed the cache by slicing its already shaped buffer.
			var whole := _shape(message, font)
			server.shaped_text_get_size(whole.get_rid())
			var start := 0
			var seed := {}
			for part in parts:
				var slice := server.shaped_text_substr(whole.get_rid(), start, part.length())
				if not slice.is_valid():
					return Vector2.ZERO
				seed[part] = _read_shaped(server, slice)
				server.free_rid(slice)
				if seed[part][0].is_empty():
					return Vector2.ZERO
				start += part.length()
			_remember_seed(message, font, server, seed)
			_pieces = seed
		var missing := 0
		for part in parts:
			if not _pieces.has(part):
				missing += 1
		if _pieces.size() + missing > PIECE_LIMIT:
			return Vector2.ZERO
		var active: Array[Array] = []
		var ascent := 0.0
		var descent := 0.0
		var width := 0.0
		for part in parts:
			if not _pieces.has(part):
				var shaped := _shared_box_run(part, font, server)
				if shaped.is_empty():
					var line := _shape(part, font)
					shaped = _read_shaped(server, line.get_rid())
				if shaped[0].is_empty():
					return Vector2.ZERO
				_pieces[part] = shaped
			var entry: Array = _pieces[part]
			active.append(entry[0])
			ascent = maxf(ascent, entry[1])
			descent = maxf(descent, entry[2])
			width += entry[3]
		# Keep the Label accessibility role and the original full text as
		# its name without asking a second Label to shape the same glyphs.
		_active = active
		_ascent = ascent
		accessibility_name = message
		_last_row = message
		_measured = Vector2(ceilf(width), ceilf(_ascent + descent))
		queue_redraw()
		return _measured

	# A and B use the same fixed suffix: one space, four boxes, two spaces.
	# Reuse a run only when shaping returned individual glyphs in that order.
	# C has a different trailing width, and all other text uses normal shaping.
	func _shared_box_run(part: String, font: Font, server: TextServer) -> Array:
		if part.length() != 8 or part[0] not in "AB":
			return []
		var sibling := ("B" if part[0] == "A" else "A") + part.substr(1)
		var seed := part.substr(0, 2) + "□□□□  "
		var prior: Array = _pieces.get(sibling, [])
		var target: Array = _pieces.get(seed, [])
		if prior.is_empty() or target.is_empty():
			return []
		var suffix: Array = prior[0]
		var prefix: Array = target[0]
		if suffix.size() != 8 or prefix.size() != 8:
			return []
		var font_ids := font.get_rids()
		var width := 0.0
		var glyphs: Array = []
		var suffix_start: int = suffix[0].start
		var prefix_start: int = prefix[0].start
		for i in 8:
			var glyph: Dictionary = prefix[i] if i < 2 else suffix[i]
			var first := prefix_start if i < 2 else suffix_start
			if glyph.repeat != 1 or glyph.start != first + i or glyph.end != first + i + 1 \
					or not glyph.font_rid.is_valid() or not server.has(glyph.font_rid):
				return []
			if i < 2 and (glyph.font_rid not in font_ids or suffix[i].font_rid != glyph.font_rid \
					or suffix[i].end != suffix_start + i + 1 or suffix[i].start != suffix_start + i):
				return []
			width += glyph.advance
			glyphs.append(glyph)
		return [glyphs, prior[1], prior[2], width]

	static func _invalidate_seed() -> void:
		_resume_seed_row = ""
		_resume_seed_context.clear()
		_resume_seed_rids.clear()
		_resume_seed.clear()

	func _seed_is_current(message: String, font: Font, server: TextServer) -> bool:
		if _resume_seed_font != font or _resume_seed_row != message or _resume_seed_context != [
				server.get_instance_id(), TranslationServer.get_locale()]:
			return false
		# The engine can release system fallback faces independently of
		# the default Theme Font. A retired RID must trigger a fresh shape.
		for rid in _resume_seed_rids:
			if not server.has(rid):
				_invalidate_seed()
				return false
		return not _resume_seed.is_empty()

	func _remember_seed(message: String, font: Font, server: TextServer, seed: Dictionary) -> void:
		if _resume_seed_font != font:
			if _resume_seed_font != null and _resume_seed_font.changed.is_connected(_invalidate_seed):
				_resume_seed_font.changed.disconnect(_invalidate_seed)
			_resume_seed_font = font
			font.changed.connect(_invalidate_seed)
		_resume_seed_row = message
		_resume_seed_context = [server.get_instance_id(), TranslationServer.get_locale()]
		_resume_seed = seed.duplicate()
		_resume_seed_rids.clear()
		for shaped: Array in seed.values():
			for glyph: Dictionary in shaped[0]:
				var rid: RID = glyph.font_rid
				if rid.is_valid() and rid not in _resume_seed_rids:
					_resume_seed_rids.append(rid)

	func reset() -> void:
		_font = null
		_last_row = ""
		_measured = Vector2.ZERO
		_pieces.clear()
		_active.clear()
		hide()

	func _shape(text: String, font: Font) -> TextLine:
		var line := TextLine.new()
		line.direction = TextServer.DIRECTION_LTR
		line.add_string(text, font, FONT_SIZE)
		return line

	func _read_shaped(server: TextServer, rid: RID) -> Array:
		var glyphs := server.shaped_text_get_glyphs(rid)
		var width := 0.0
		for glyph: Dictionary in glyphs:
			width += glyph.advance * float(glyph.repeat)
		return [glyphs, server.shaped_text_get_ascent(rid),
			server.shaped_text_get_descent(rid), width]

	func _draw() -> void:
		var server := TextServerManager.get_primary_interface()
		var x := 0.0
		for glyphs in _active:
			for glyph: Dictionary in glyphs:
				for repeat in int(glyph.repeat):
					if glyph.font_rid.is_valid():
						server.font_draw_glyph(glyph.font_rid, get_canvas_item(), glyph.font_size,
							Vector2(x, _ascent) + glyph.offset, glyph.index, TEXT_COLOR)
					x += glyph.advance

var text := ""
var _plate := StyleBoxFlat.new()
var _empty_plate := StyleBoxEmpty.new()
var _lines: Array[Label] = []
var _fallback: Label
var _coverage: CoverageLine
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
	_coverage = CoverageLine.new()
	_coverage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coverage.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_coverage.hide()
	add_child(_coverage)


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
	if is_instance_valid(_coverage):
		_coverage.reset()
	_layout_status.call_deferred()


func _layout_status() -> void:
	_layout_pending = false
	var parts := text.split("\n")
	# A different layout direction or extended translations can still use
	# the original single Label layout rather than a hand-composed paragraph.
	if is_layout_rtl() or parts.size() > LINE_LIMIT or parts.has(""):
		_coverage.hide()
		_show_undivided(text)
		return
	if _fallback != null and _fallback.visible:
		_fallback.visible = false
		add_theme_stylebox_override("panel", _plate)
	var width := 0.0
	var bottom := PAD_T
	var uses_coverage := false
	var spacing := _lines[0].get_theme_constant("line_spacing") + _lines[0].get_theme_constant("paragraph_spacing")
	for i in _lines.size():
		var line := _lines[i]
		if i >= parts.size():
			line.hide()
			continue
		var measured := Vector2.ZERO
		if i == 1:
			measured = _coverage.set_row(parts[i], line)
		if measured != Vector2.ZERO:
			line.hide()
			_coverage.position = Vector2(PAD_H, bottom)
			_coverage.size = measured
			uses_coverage = true
		else:
			line.show()
			if line.text != parts[i]:
				line.text = parts[i]
			measured = line.get_combined_minimum_size()
			line.size = measured
			line.position = Vector2(PAD_H, bottom)
		width = maxf(width, measured.x)
		bottom += measured.y
		if i + 1 < parts.size():
			bottom += spacing
	_coverage.visible = uses_coverage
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
