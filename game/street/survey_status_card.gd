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


# Process-wide and best effort. An accepted boarding can prepare the stock
# coverage glyphs on a low-priority worker. The HUD never waits on that worker,
# changes a font or takes a different layout path for an early F press.
static var _prepared_font := false


class CoverageGlyphPreparation extends Node:
	const EMPTY_ROW := "A □□□□  B □□□□  C □□□□  ·  0/12 m²  ·  RMSE —  ·  0 Coords"
	class Prepared extends RefCounted:
		var seed: Dictionary = {}
		var filled_face := RID()

	var _font: Font
	var _task := -1
	var _target: WeakRef
	var _prepared := Prepared.new()
	var _locale: String
	var _server_id := 0
	var _font_changed := false

	func _init(font: Font, coverage: Label) -> void:
		_font = font
		_target = weakref(coverage)
		_locale = TranslationServer.get_locale()

	func _ready() -> void:
		var ts := TextServerManager.get_primary_interface()
		_server_id = ts.get_instance_id()
		_font.changed.connect(_note_font_change)
		var stock_shape := (_locale == "en" or _locale.begins_with("en_")) and _font.get_opentype_features().is_empty()
		_task = WorkerThreadPool.add_task(_shape_symbols.bind(ts, _font.get_rids(), _prepared, stock_shape), false,
			"Prepare Depot survey coverage symbols")
		if _task < 0:
			queue_free()

	func _process(_delta: float) -> void:
		if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			var target: Variant = _target.get_ref()
			var font: Font = ThemeDB.get_default_theme().get_font("font", "Label")
			if target != null and not _font_changed and font == _font \
					and _locale == TranslationServer.get_locale() \
					and _server_id == TextServerManager.get_primary_interface().get_instance_id() \
					and not _prepared.seed.is_empty():
				target.accept_prepared(EMPTY_ROW, _font, _prepared.seed, _prepared.filled_face)
			queue_free()

	func _exit_tree() -> void:
		# This worker lives under the persistent root, not the Street scene.
		# On shutdown, join before the renderer frees its TextServer data.
		# Boarding, drawing and normal scene changes never wait here.
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1

	func _note_font_change() -> void:
		_font_changed = true

	static func _shape_symbols(ts: TextServer, fonts: Array[RID], prepared: Prepared, prepare_full_row: bool) -> void:
		# Keep the font resource alive on the main thread in the owning node.
		# Only the TextServer and this private shaping RID are used here.
		var row := ts.create_shaped_text(TextServer.DIRECTION_LTR)
		# The trailing filled square keeps the original glyph warmup
		# without taking a second shaping pass on the boarding worker.
		var warm := EMPTY_ROW + " ■" if prepare_full_row else "□■"
		if ts.shaped_text_add_string(row, warm, fonts, FONT_SIZE):
			ts.shaped_text_get_size(row)
			if not prepare_full_row:
				ts.free_rid(row)
				return
			var seed := {}
			var start := 0
			for part: String in [EMPTY_ROW.substr(0, 8), EMPTY_ROW.substr(8, 8), EMPTY_ROW.substr(16, 6), EMPTY_ROW.substr(22)]:
				var slice := ts.shaped_text_substr(row, start, part.length())
				if not slice.is_valid():
					seed.clear()
					break
				var entry := CoverageLine._read_shaped(ts, slice)
				ts.free_rid(slice)
				if entry[0].is_empty():
					seed.clear()
					break
				seed[part] = entry
				start += part.length()
			prepared.seed = seed
			# The stock warmup already shaped the terminal filled square.
			# Keep just its fallback face, without shaping extra text.
			if OS.has_feature("linux") and not seed.is_empty():
				var last := ts.shaped_text_substr(row, warm.length() - 1, 1)
				if last.is_valid():
					var one := ts.shaped_text_get_glyphs(last)
					ts.free_rid(last)
					if one.size() == 1 and one[0].repeat == 1 and one[0].font_rid.is_valid():
						prepared.filled_face = one[0].font_rid
		ts.free_rid(row)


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
	static var _resume_filled_face := RID()
	var _panel_fonts: Array[RID] = []
	var _panel_source: Array[String] = []
	var _panel_context: Array = []
	var _from_prepared := false
	var _use_panel_fallback := true # The reference test disables this on a separate card.
	var _grammar: RegEx
	var _pieces: Dictionary = {}
	var _active: Array[Array] = []
	var _ascent := 0.0
	var _font: Font
	var _last_row := ""
	var _seen_filled_row := false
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
		if _font != font or (not _panel_fonts.is_empty() and _panel_context[1] != TranslationServer.get_locale()):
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
			_from_prepared = true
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
				var shaped := _first_open_led(part, font, server)
				if shaped.is_empty():
					shaped = _shared_box_run(part, font, server)
				# Let the first changed row follow the established capture path.
				# Only reuse a third-panel run after actual filled cells were shown.
				if shaped.is_empty() and _seen_filled_row:
					shaped = _shared_third_box_run(part, font, server)
				if shaped.is_empty() and _use_panel_fallback and _seen_filled_row and _is_eligible_panel(part) \
						and part.substr(2, 4).contains("■"):
					# Defer even fallback inspection until a later panel needs it.
					# Just remember the first capture's parts, already shaped below.
					if not _panel_source.is_empty():
						var sources := _panel_source
						_panel_source = []
						_learn_panels(sources, font, server)
					if not _panel_fonts.is_empty():
						shaped = _shape_open_led_panel(part, font, server)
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
		if not _seen_filled_row:
			_seen_filled_row = message.left(22).contains("■")
			if _seen_filled_row and _use_panel_fallback:
				_panel_source = parts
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

	# Each panel uses four independent square glyphs. Keep its own
	# letter and spacing; C terminates at the last square, unlike A/B.
	func _shared_third_box_run(part: String, font: Font, server: TextServer) -> Array:
		if part.length() not in [6, 8] or part[0] not in "ABC" or part[1] != " ":
			return []
		var n := 6 if part[0] == "C" else 8
		if part.length() != n or (n == 8 and part.substr(6) != "  "):
			return []
		var cells := part.substr(2, 4)
		for cell in cells:
			if cell not in "□■":
				return []
		var seed := part.substr(0, 2) + "□□□□" + part.substr(6)
		var target: Array = _pieces.get(seed, [])
		if target.is_empty():
			return []
		for name: String in ["A", "B", "C"]:
			if name == part[0] or (name != "C" and part[0] != "C"):
				continue
			var peer := name + " " + cells + ("" if name == "C" else "  ")
			var prior: Array = _pieces.get(peer, [])
			if prior.is_empty():
				continue
			var composed := _join_box_run(prior, target, n, font, server)
			if not composed.is_empty():
				return composed
		return []

	func _join_box_run(prior: Array, target: Array, n: int, font: Font, server: TextServer) -> Array:
		var donor: Array = prior[0]
		var original: Array = target[0]
		if donor.size() < 6 or original.size() != n:
			return []
		var font_ids := font.get_rids()
		var width := 0.0
		var glyphs: Array = []
		var donor_start: int = donor[0].start
		var original_start: int = original[0].start
		for i in n:
			var use_donor := i >= 2 and i < 6
			var glyph: Dictionary = donor[i] if use_donor else original[i]
			var first := donor_start if use_donor else original_start
			if glyph.repeat != 1 or glyph.start != first + i or glyph.end != first + i + 1 \
					or not glyph.font_rid.is_valid() or not server.has(glyph.font_rid):
				return []
			if not use_donor and glyph.font_rid not in font_ids:
				return []
			width += glyph.advance
			glyphs.append(glyph)
		return [glyphs, maxf(prior[1], target[1]), maxf(prior[2], target[2]), width]



	func _learn_panels(parts: Array[String], font: Font, server: TextServer) -> void:
		var locale := TranslationServer.get_locale()
		var base := font.get_rids()
		if not OS.has_feature("linux") or (locale != "en" and not locale.begins_with("en_")) or base.size() != 1 \
				or not server.has(base[0]) or server.font_get_name(base[0]) != "Open Sans SemiBold" or not font.get_opentype_features().is_empty():
			return
		var open_rid := RID()
		var filled := RID()
		var witness := ""
		for part: String in parts:
			# Learn only from a real open-led mixed panel after native shaping.
			if not _is_eligible_panel(part) or part[2] != "□" or part.substr(2, 4).find("■") < 0:
				continue
			var glyphs: Array = _pieces[part][0]
			if glyphs.size() != part.length():
				continue
			var start: int = glyphs[0].start
			open_rid = RID()
			filled = RID()
			for i in glyphs.size():
				var glyph: Dictionary = glyphs[i]
				var rid: RID = glyph.font_rid
				var is_cell := i >= 2 and i < 6
				var open := is_cell and part[i] == "□"
				var expected: RID = (open_rid if open else filled) if is_cell else base[0]
				if glyph.repeat != 1 or glyph.start != start + i or glyph.end != start + i + 1 \
						or glyph.font_size != FONT_SIZE or not rid.is_valid() or not server.has(rid) \
						or (expected.is_valid() and rid != expected):
					open_rid = RID()
					filled = RID()
					break
				if is_cell and open:
					open_rid = rid
				elif is_cell:
					filled = rid
			if open_rid.is_valid() and filled.is_valid():
				witness = part
				break
		if not open_rid.is_valid() or not filled.is_valid():
			return
		if [server.font_get_name(open_rid), server.font_get_name(filled)] not in [
				["Carlito", "DejaVu Sans"], ["DejaVu Sans", "DejaVu Sans"],
				["Liberation Mono", "Liberation Mono"], ["Noto Sans Mono", "Noto Sans Mono"]]:
			return
		_panel_fonts = base.duplicate()
		for rid: RID in [open_rid, filled]:
			if rid not in _panel_fonts:
				_panel_fonts.append(rid)
		_panel_context = [server.get_instance_id(), locale]
		# Reject a Linux font configuration unless the exact fallback order
		# reproduces the glyphs and metrics that the full native path showed.
		if _shape_open_led_panel(witness, font, server) != _pieces[witness]:
			_panel_fonts.clear()
			_panel_context.clear()


	# This path only reuses the two actual system fallback faces already
	# seen in the stock Linux warmup. Other shapes and fonts stay native.
	func _first_open_led(part: String, font: Font, server: TextServer) -> Array:
		if _seen_filled_row or not _from_prepared or not _use_panel_fallback \
				or not _is_eligible_panel(part) or not part.substr(2, 4).contains("■") \
				or not OS.has_feature("linux") or not font.get_opentype_features().is_empty() \
				or not _seed_is_current(CoverageGlyphPreparation.EMPTY_ROW, font, server):
			return []
		var ids := font.get_rids()
		if ids.size() != 1 or not server.has(ids[0]) or server.font_get_name(ids[0]) != "Open Sans SemiBold":
			return []
		var seed := part.substr(0, 2) + "□□□□" + part.substr(6)
		var prepared: Array = _pieces.get(seed, [])
		if prepared.is_empty():
			return []
		var empty: Array = prepared[0]
		if empty.size() != part.length():
			return []
		var opening: RID = empty[2].font_rid
		var filled := _resume_filled_face
		if not server.has(opening) or not filled.is_valid() or not server.has(filled):
			return []
		# Only the exact known mixed Linux configuration, open-led cells
		# or an entirely filled panel. Mixed filled-first rows stay native.
		if server.font_get_name(opening) != "Carlito" or server.font_get_name(filled) != "DejaVu Sans":
			return []
		var local_faces: Array[RID] = ids.duplicate()
		for face: RID in [opening, filled]:
			if face not in local_faces:
				local_faces.append(face)
		var result := _shape_with_faces(part, local_faces, server)
		if result.is_empty() or result[0].size() != part.length():
			return []
		for i in part.length():
			var item: Dictionary = result[0][i]
			var expected: RID = local_faces[0] if i < 2 or i >= 6 else (opening if part[i] == "□" else filled)
			if item.font_rid != expected or item.start != i or item.end != i + 1 or item.repeat != 1:
				return []
		return result

	func _shape_open_led_panel(part: String, font: Font, server: TextServer) -> Array:
		# An open first cell can select a different fallback for the
		# whole run than a filled first cell. Leave mixed filled-first
		# strings entirely on the normal shaping path.
		if not _is_eligible_panel(part) or not part.substr(2, 4).contains("■") \
				or _panel_fonts.is_empty() or _font != font \
				or _panel_context != [server.get_instance_id(), TranslationServer.get_locale()]:
			return []
		var rids := font.get_rids()
		if rids.size() != 1 or rids[0] != _panel_fonts[0] or not font.get_opentype_features().is_empty():
			return []
		for rid in _panel_fonts:
			if not server.has(rid):
				return []
		return _shape_with_faces(part, _panel_fonts, server)

	func _shape_with_faces(part: String, fonts: Array[RID], server: TextServer) -> Array:
		var handle := server.create_shaped_text(TextServer.DIRECTION_LTR)
		if not server.shaped_text_add_string(handle, part, fonts, FONT_SIZE):
			server.free_rid(handle)
			return []
		var result := _read_shaped(server, handle)
		server.free_rid(handle)
		return result

	func _is_eligible_panel(part: String) -> bool:
		if part.length() not in [6, 8] or part[0] not in "ABC" or part[1] != " ":
			return false
		var cells := part.substr(2, 4)
		if cells[0] != "□" and cells != "■■■■":
			return false
		for cell: String in cells:
			if cell not in "□■":
				return false
		return part.length() == 6 if part[0] == "C" else part.length() == 8 and part.substr(6) == "  "

	static func _invalidate_seed() -> void:
		_resume_seed_row = ""
		_resume_seed_context.clear()
		_resume_seed_rids.clear()
		_resume_seed.clear()
		_resume_filled_face = RID()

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
		_resume_filled_face = RID()
		_resume_seed_rids.clear()
		for shaped: Array in seed.values():
			for glyph: Dictionary in shaped[0]:
				var rid: RID = glyph.font_rid
				if rid.is_valid() and rid not in _resume_seed_rids:
					_resume_seed_rids.append(rid)

	func accept_prepared(message: String, font: Font, prepared: Dictionary, filled_face := RID()) -> void:
		# The weak target must still be alive, and a prompt opened while the
		# worker ran has already used the normal synchronous path.
		if not _pieces.is_empty() or not _resume_seed.is_empty():
			return
		var server := TextServerManager.get_primary_interface()
		_remember_seed(message, font, server, prepared)
		if filled_face.is_valid() and server.has(filled_face):
			_resume_filled_face = filled_face
			if filled_face not in _resume_seed_rids:
				_resume_seed_rids.append(filled_face)

	func reset() -> void:
		_panel_fonts.clear()
		_panel_source.clear()
		_panel_context.clear()
		_font = null
		_last_row = ""
		_seen_filled_row = false
		_from_prepared = false
		_measured = Vector2.ZERO
		_pieces.clear()
		_active.clear()
		hide()

	func _shape(text: String, font: Font) -> TextLine:
		var line := TextLine.new()
		line.direction = TextServer.DIRECTION_LTR
		line.add_string(text, font, FONT_SIZE)
		return line

	static func _read_shaped(server: TextServer, rid: RID) -> Array:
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


func prepare_coverage_font() -> void:
	if _prepared_font or OS.get_processor_count()<4 or is_layout_rtl() \
			or DisplayServer.accessibility_screen_reader_active()>0 or _lines.size()<2:
		return
	var line := _lines[1]
	var font := line.get_theme_font("font")
	if font == null or font != ThemeDB.get_default_theme().get_font("font", "Label") \
			or line.get_theme_font_size("font_size") != FONT_SIZE \
			or line.get_theme_constant("outline_size") != 0 \
			or line.get_theme_color("font_shadow_color").a != 0.0:
		return
	_prepared_font = true
	get_tree().root.add_child.call_deferred(CoverageGlyphPreparation.new(font, _coverage))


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
	if not is_inside_tree() or not get_tree().has_meta("private_sim_timing"):
		_private_layout_status()
		return
	var begin := Time.get_ticks_usec()
	_private_layout_status()
	var elapsed := Time.get_ticks_usec() - begin
	var counters: Dictionary = get_tree().get_meta("private_sim_timing")
	var row: Vector2i = counters.get("hud.layout",Vector2i.ZERO)
	counters["hud.layout"] = row + Vector2i(1,elapsed)


func _private_layout_status() -> void:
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

