extends Control
## Read-only original fraction worksheet. Never reads/writes a campaign save.
const Scope=preload("res://science/hist05_face_scope.gd")
const Fixture=preload("res://campaign/hist05_scope_inputs.json")
@onready var card:VBoxContainer=$Center/Content
var _second:=false
var _pt:=false
func _ready()->void:
    card.get_node("Back").pressed.connect(_leave)
    card.get_node("Options/Case").pressed.connect(_toggle_case)
    card.get_node("Options/Language").pressed.connect(_toggle_language)
    card.get_node("Options/Case").grab_focus()
    _present()
func _toggle_case()->void:
    _second=not _second
    _present()
func _toggle_language()->void:
    _pt=not _pt
    _present()
func _leave()->void:
    get_tree().change_scene_to_file("res://campaign/hist_05_reference_briefing.tscn")
func _unhandled_input(event:InputEvent)->void:
    if event.is_action_pressed("ui_cancel"):
        get_viewport().set_input_as_handled()
        _leave()
func _present()->void:
    var source:Dictionary=Fixture.data
    var name:="one-more-invalid" if _second else "inclusive-limit"
    var result:=Scope.evaluate(source.cases[name],source.faces,source.required_stop_ids)
    var eligible:int=result.fraction_face_ids.size()
    var all:int=result.full_selected_sweep_ids.size()
    var n:int=result.valid_face_count
    card.get_node("Heading").text="HIST-05 · Fração de imagens" if _pt else "HIST-05 · Image fraction"
    card.get_node("Status").text="Exercício de referência · Sem progresso de campanha" if _pt else "Reference exercise · No campaign progress"
    card.get_node("Rule").text=("Contam apenas faces de câmera 360°, adquiridas das 10h até antes das 16h, que observaram pelo menos uma das seis placas. Cada face selecionada conta uma vez." if _pt else "Count only 360° camera faces acquired from 10:00 until before 16:00 that observed at least one of the six stop signs. Each selected face counts once.")
    card.get_node("CaseLabel").text=("Mais uma face inválida selecionada" if _second else "Limite inclusivo") if _pt else ("One more invalid face selected" if _second else "Inclusive threshold")
    var verdict:String=("PASSA" if result.valid_image_fraction_passed else "NÃO PASSA") if _pt else ("PASSES" if result.valid_image_fraction_passed else "FAILS")
    var percentage:float=result.valid_image_fraction*100
    var percent_text:="%.2f" % percentage
    if _pt:percent_text=percent_text.replace(".",",")
    card.get_node("Result").text="%d / %d = %s%% · %s" % [n,eligible,percent_text,verdict]
    card.get_node("Result").modulate=Color("#9be2b3") if result.valid_image_fraction_passed else Color("#efb08d")
    card.get_node("Sweep").text=("Seleção completa: %d faces únicas · %d no denominador · %d fora da fração" if _pt else "Full selected sweep: %d unique faces · %d in denominator · %d outside fraction") % [all,eligible,all-eligible]
    card.get_node("Excluded").text=("As quatro faces fora da fração permanecem na seleção: 09:59:59, 16:00:00, câmera não panorâmica e feição não relacionada." if _pt else "The four faces outside the fraction remain selected: 09:59:59, 16:00:00, non-panoramic camera and unrelated feature.")
    card.get_node("Limit").text=("Privacidade, formato, seis pontos reconstruídos e RMSE das checagens não são avaliados neste exercício." if _pt else "Privacy, format, six reconstructed stops and independent-check RMSE are not assessed here.")
    card.get_node("Options/Case").text=("Remover face inválida adicional" if _second else "Incluir mais uma face inválida") if _pt else ("Remove additional invalid face" if _second else "Include one more invalid face")
    card.get_node("Options/Language").text="English" if _pt else "Português"
    card.get_node("Back").text="Voltar ao briefing" if _pt else "Back to briefing"
