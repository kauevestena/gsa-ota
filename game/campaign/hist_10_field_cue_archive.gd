extends Control
const Catalog = preload("res://campaign/hist10_original_field_cues.json")
const BACK := "res://campaign/hist_10_works_practice.tscn"
const GROUPS := [[0,1],[2,3,4,5],[6,7,8],[9,10,11,12,13,14]]
const EN := ["Briefing","Transfer","Recovery","Review"]
const PT := ["Instruções","Transferência","Recuperação","Revisão"]
@onready var card:VBoxContainer=$Center/Content
var group:=0
var index:=0
var pt:=false

func _ready()->void:
	card.get_node("Options/Group").pressed.connect(_next_group)
	card.get_node("Options/Cue").pressed.connect(_next_cue)
	card.get_node("Options/Language").pressed.connect(_language)
	card.get_node("Back").pressed.connect(_back)
	card.get_node("Options/Group").grab_focus()
	_present()
func _next_group()->void:
	group=(group+1)%GROUPS.size();index=0;_present()
func _next_cue()->void:
	index=(index+1)%GROUPS[group].size();_present()
func _language()->void:
	pt=not pt;_present()
func _back()->void:
	get_tree().change_scene_to_file(BACK)
func _unhandled_input(event:InputEvent)->void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled();_back()
func _present()->void:
	var c:Dictionary=Catalog.data.cues[GROUPS[group][index]]
	card.get_node("Heading").text="Obra Fantasma" if pt else "Ghost Construction"
	card.get_node("Subtitle").text="HIST-10 · Transferência e revisão da obra" if pt else "HIST-10 · Worksite transfer and review"
	card.get_node("Status").text="Arquivo do jogo original · Não é estado atual" if pt else "Original game archive · Not current state"
	var label:="Instrução original" if pt else "Original instruction"
	if c.kind == "direction_label":
		label="Direção original" if pt else "Original direction label"
	elif c.kind in ["status","conditional_feedback","review_label"]:
		label="Modelo original · Nenhum evento ou valor atual" if pt else "Original template · No current event or value"
	card.get_node("CueType").text=label
	card.get_node("CueText").text=c.text["pt-BR" if pt else "en-US"]
	card.get_node("Foot").text="Teclas e locais são do original. Avisos e valores entre chaves são modelos, não eventos ou medições. Nada é registrado." if pt else "Keys and locations describe the original game. Notices and brace values are templates, not events or measurements. Nothing is recorded."
	card.get_node("Options/Group").text=(PT if pt else EN)[group]
	card.get_node("Options/Cue").text=("Trecho %d/%d" if pt else "Cue %d/%d")%[index+1,GROUPS[group].size()]
	card.get_node("Options/Language").text="English" if pt else "Português"
	card.get_node("Back").text="Voltar à prática da obra" if pt else "Back to works practice"
