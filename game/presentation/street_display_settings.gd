extends VBoxContainer
## Depot-only, session-local display effects. Scientific review and other
## scenes do not create this panel or inherit its state.
const Filter = preload("res://presentation/daguerreotype_view.gd")

var _filter: Filter
var _box: PanelContainer
var _sepia: CheckButton
var _dither: CheckButton
var _open: Button


func _init(filter: Filter) -> void:
	_filter = filter


func _ready() -> void:
	name = "StreetDisplaySettings"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pt := TranslationServer.get_locale().begins_with("pt")
	_box = PanelContainer.new()
	_box.name = "Options"
	var body := VBoxContainer.new()
	_box.add_child(body)
	var note := Label.new()
	note.text = "Apenas visual" if pt else "Display only"
	body.add_child(note)
	_sepia = CheckButton.new()
	_sepia.name = "Sepia"
	_sepia.text = "Filtro Sépia Daguerreótipo" if pt else "Daguerreotype Sepia Filter"
	body.add_child(_sepia)
	_sepia.toggled.connect(_sync_effects)
	_dither = CheckButton.new()
	_dither.name = "Dither"
	_dither.text = "Pontilhado retrô" if pt else "Retro dithering"
	body.add_child(_dither)
	_dither.toggled.connect(_sync_effects)
	add_child(_box)
	_box.hide()
	_open = Button.new()
	_open.name = "Display"
	_open.text = "Exibição (F8)" if pt else "Display settings (F8)"
	_open.size_flags_horizontal = Control.SIZE_SHRINK_END
	_open.pressed.connect(_toggle)
	add_child(_open)
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	# Anchor the right/bottom edge as the options open or resize, with the
	# top-left always derived from localized label metrics.
	minimum_size_changed.connect(_fit_panel)
	_fit_panel()


func _fit_panel() -> void:
	var minimum := get_combined_minimum_size()
	offset_left = -16.0 - minimum.x
	offset_right = -16.0
	offset_top = -12.0 - minimum.y
	offset_bottom = -12.0


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F8:
		_toggle()
		get_viewport().set_input_as_handled()


func _toggle() -> void:
	_box.visible = not _box.visible
	if _box.visible:
		_sepia.grab_focus()
	else:
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and (focused==_open or _box.is_ancestor_of(focused)):
			focused.release_focus()
	_fit_panel()


func _sync_effects(_ignored: bool) -> void:
	_filter.set_style(_sepia.button_pressed, _dither.button_pressed)
