extends Control
const Catalog = preload("res://campaign/hist11_original_field_cues.json")
const BACK := "res://campaign/hist_11_reference_briefing.tscn"
const GROUPS := [[0,1],[2,3,8,9],[4,5,6,7,10,11],[12,13]]
const EN := ["Briefing","Collection","Review","Calendar"]
const PT := ["Instruções","Coleta","Revisão","Calendário"]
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
	card.get_node("Heading").text="O Grande Levantamento" if pt else "The Great Survey"
	card.get_node("Subtitle").text="HIST-11 · Campo, escritório e prazo" if pt else "HIST-11 · Field, Office and calendar"
	card.get_node("Status").text="Arquivo do jogo original · Não é estado atual" if pt else "Original game archive · Not current state"
	var label:="Instrução original" if pt else "Original instruction"
	if c.kind == "direction_label":
		label="Direção original" if pt else "Original direction label"
	elif c.kind in ["status","status_label","review_label","display_label"]:
		label="Modelo original · Nenhuma medição ou liberação" if pt else "Original template · No measurement or unlock"
	card.get_node("CueType").text=label
	card.get_node("CueText").text=c.text["pt-BR" if pt else "en-US"]
	card.get_node("Foot").text="Teclas e locais são do original. Chaves e rótulos de estado são modelos, não medições, prazos ou liberações. Nada é registrado." if pt else "Keys and locations describe the original. Braces and status labels are templates, not measurements, deadlines or unlocks. Nothing is recorded."
	card.get_node("Options/Group").text=(PT if pt else EN)[group]
	card.get_node("Options/Cue").text=("Trecho %d/%d" if pt else "Cue %d/%d")%[index+1,GROUPS[group].size()]
	card.get_node("Options/Language").text="English" if pt else "Português"
	card.get_node("Back").text="Voltar ao briefing do final" if pt else "Back to finale briefing"
