extends Control
## The exact original terminology is a reference, not the acquired article book.
const CATALOG = preload("res://campaign/original_bilingual_glossary.json")
const GEOPEDIA := "res://campaign/story_geopedia.tscn"
const CONTEXT := {
	"overlap": ["Larger-footprint denominator; missing geometry is not measured zero.", "Denominador da maior pegada; falta de geometria não é zero medido."],
	"dgnss": ["0.02 m/km describes the original rental-base residual model, not a universal error or new RTK condition.", "0,02 m/km descreve o modelo original de resíduo da base alugada, não erro universal ou nova condição RTK."],
	"density": ["Generic definition only. No grid, article unlock or acceptance threshold is chosen.", "Apenas definição genérica. Não escolhe grade, desbloqueia artigo nem define limite de aceitação."],
}
var _index := 0
var _language := 0
@onready var _panel: VBoxContainer = $Center/Content


func _ready() -> void:
	_language = int(get_tree().get_meta("glossary_language", 0))
	_panel.get_node("Navigation/Previous").pressed.connect(_move.bind(-1))
	_panel.get_node("Navigation/Next").pressed.connect(_move.bind(1))
	_panel.get_node("Navigation/Language").pressed.connect(_toggle_language)
	_panel.get_node("Back").pressed.connect(_leave)
	_panel.get_node("Back").grab_focus()
	_present()


func _move(step: int) -> void:
	_index = posmod(_index + step, CATALOG.data.entries.size())
	_present()


func _toggle_language() -> void:
	_language = 1 - _language
	_present()


func _present() -> void:
	var pt := _language == 1
	var row: Dictionary = CATALOG.data.entries[_index]
	_panel.get_node("Heading").text = ("Glossário original · %d/%d" if pt else "Original glossary · %d/%d") % [_index + 1, CATALOG.data.entries.size()]
	_panel.get_node("Term").text = row.pt_BR if pt else row.en_US
	_panel.get_node("TermId").text = row.term_id
	_panel.get_node("Definition").text = row.definition_pt_BR if pt else row.definition_en_US
	_panel.get_node("Usage").text = ("Nota original: " if pt else "Original usage note (PT-BR): ") + row.usage_note
	_panel.get_node("Context").text = CONTEXT[row.term_id][_language] if CONTEXT.has(row.term_id) else ""
	_panel.get_node("Context").visible = CONTEXT.has(row.term_id)
	_panel.get_node("Notice").text = "Consulta de referência: não concede artigo ou progresso." if pt else "Reference reading: no article unlock or progress."
	_panel.get_node("Navigation/Previous").text = "Anterior" if pt else "Previous"
	_panel.get_node("Navigation/Next").text = "Próximo" if pt else "Next"
	_panel.get_node("Navigation/Language").text = "English" if pt else "Português"
	_panel.get_node("Back").text = "Voltar à Geopédia" if pt else "Back to Geopédia"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().set_meta("glossary_language", _language)
	get_tree().change_scene_to_file(GEOPEDIA)
