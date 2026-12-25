extends Control
## Original product vision d1391d81 and shared gameplay beb096d0; read-only.
const COPY := [
	["São Datum · Elias Anacleto", "Elias recently graduated in cartographic engineering. Unemployed and penniless, he inherits a handcart and the hen Gimbalina from his grandmother.",
		"Outdated maps sustain land grabbing, clandestine construction and bureaucracy. Elias begins mobile mapping with the handcart and works toward an MMS van.",
		"He drives, plans, calibrates and negotiates instead of fighting. Contracts yield survey data approved by quality control; Coords are the in-world currency.",
		"Original campaign premise. Reading does not start a contract, grant a vehicle or change your balance.", "Português", "Back to Story"],
	["São Datum · Elias Anacleto", "Elias é recém-formado em Engenharia Cartográfica. Sem emprego e sem dinheiro, herda da avó um carrinho de mão e a galinha Gimbalina.",
		"Mapas desatualizados sustentam grilagem, obras clandestinas e burocracia. Elias começa o levantamento móvel com o carrinho e busca chegar à van MMS.",
		"Ele dirige, planeja, calibra e negocia em vez de combater. Os contratos resultam em dados aprovados pelo controle de qualidade; Coords são a moeda do jogo.",
		"Premissa original da campanha. A leitura não inicia contrato, entrega veículo nem altera o saldo.", "English", "Voltar à história"]
]
var _locale := 0
@onready var _panel: VBoxContainer = $Center/Content

func _ready() -> void:
	_panel.get_node("Language").pressed.connect(_toggle)
	_panel.get_node("Back").pressed.connect(_leave)
	_refresh()
	_panel.get_node("Back").grab_focus()

func _toggle() -> void:
	_locale = 1 - _locale
	_refresh()

func _refresh() -> void:
	var names := ["Heading","Inheritance","Conflict","Goal","Scope","Language","Back"]
	for i in names.size():
		_panel.get_node(names[i]).text = COPY[_locale][i]

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()

func _leave() -> void:
	get_tree().change_scene_to_file("res://campaign/story_briefing.tscn")
