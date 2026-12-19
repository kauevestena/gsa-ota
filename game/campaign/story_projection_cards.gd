extends Control
## Read-only original F18 reference text. Does not award or collect a card.

const CATALOG := "res://campaign/projection_card_catalog.json"
const STORY := "res://campaign/story_briefing.tscn"
const LANGUAGE := ["en-US", "pt-BR"]
const CAPTIONS := [
	["Projection cards", "Application", "Distortion", "Previous", "Next", "Português", "Back to Story",
		"Reference only. These cards do not change the local metric ENU or your progress."],
	["Cartas de projeção", "Aplicação", "Distorção", "Anterior", "Próxima", "English", "Voltar à história",
		"Somente consulta. As cartas não alteram o ENU métrico local nem o progresso."],
]
@onready var _panel: VBoxContainer = $Center/Content
var _cards: Array = []
var _index := 0
var _language := 0


func _ready() -> void:
	var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	_panel.get_node("Navigation/Previous").pressed.connect(_move.bind(-1))
	_panel.get_node("Navigation/Next").pressed.connect(_move.bind(1))
	_panel.get_node("Navigation/Language").pressed.connect(_toggle_language)
	_panel.get_node("Back").pressed.connect(_leave)
	_panel.get_node("Back").grab_focus()
	if not catalog is Dictionary or catalog.get("schema_version") != "0.1.0" \
			or catalog.get("scope") != "projection_card_reference_text" \
			or not catalog.get("cards") is Array or catalog.cards.size() != 6:
		_panel.get_node("Card").text = "Projection reference unavailable."
		_panel.get_node("Navigation").hide()
		return
	_cards = catalog.cards
	_present()


func _move(step: int) -> void:
	_index = posmod(_index + step, _cards.size())
	_present()


func _toggle_language() -> void:
	_language = 1 - _language
	_present()


func _present() -> void:
	var row: Dictionary = _cards[_index]
	var locale: String = LANGUAGE[_language]
	var captions: Array = CAPTIONS[_language]
	_panel.get_node("Heading").text = "%s · %d/%d" % [captions[0], _index + 1, _cards.size()]
	_panel.get_node("Card").text = row.title[locale]
	_panel.get_node("Application").text = "%s: %s" % [captions[1], row.application[locale]]
	_panel.get_node("Distortion").text = "%s: %s" % [captions[2], row.distortion[locale]]
	_panel.get_node("Navigation/Previous").text = captions[3]
	_panel.get_node("Navigation/Next").text = captions[4]
	_panel.get_node("Navigation/Language").text = captions[5]
	_panel.get_node("Back").text = captions[6]
	_panel.get_node("Note").text = captions[7]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(STORY)
