extends Control
## Read the source-localized briefing without changing any worksite practice state.

const Archive = preload("res://campaign/hist10_original_briefing.json")
var _portuguese := false
@onready var _card: VBoxContainer = $Center/Content


func _ready() -> void:
	_card.get_node("Language").pressed.connect(_switch)
	_card.get_node("Back").pressed.connect(_leave)
	_present()
	_card.get_node("Language").grab_focus()


func _switch() -> void:
	_portuguese = not _portuguese
	_present()


func _present() -> void:
	var original: Dictionary = Archive.data.locales["pt-BR" if _portuguese else "en-US"]
	_card.get_node("Heading").text = "HIST-10 · " + original.title
	_card.get_node("Summary").text = original.summary
	_card.get_node("Notice").text = (
		"Apenas briefing original. A leitura não inicia a missão, não desbloqueia a van nem concede o veículo."
		if _portuguese else "Original briefing only. Reading does not start the job, unlock the van, or grant ownership."
	)
	_card.get_node("Language").text = "English" if _portuguese else "Português"
	_card.get_node("Back").text = "Voltar ao exercício" if _portuguese else "Back to practice"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_10_works_practice.tscn")
