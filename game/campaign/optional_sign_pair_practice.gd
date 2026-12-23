extends Control
## Source-pinned fictional reference: no save, job, equipment or career.
const Fixture=preload("res://campaign/proc_placas_relative_pairs.json")
const Checks=preload("res://science/optional_sign_pairs.gd")
const RETURN:="res://campaign/hist_04_reference_briefing.tscn"
const NAMES:=[["Common translation","Translação comum"],["Height-only discrepancy","Erro somente em altura"],
	["Missing middle sign","Placa intermediária ausente"],["Missing end sign","Última placa ausente"],
	["Below limit","Abaixo do limite"],["Above limit","Acima do limite"]]
@onready var card:VBoxContainer=$Center/Content
var _index:=0
var _pt:=false
func _ready()->void:
	card.get_node("Options/Case").pressed.connect(_next)
	card.get_node("Options/Language").pressed.connect(_language)
	card.get_node("Back").pressed.connect(_leave)
	card.get_node("Options/Case").grab_focus()
	_present()
func _next()->void:
	_index=(_index+1)%Fixture.data.cases.size();_present()
func _language()->void:
	_pt=not _pt;_present()
func _number(v:Variant)->String:
	if v==null:return "ausente" if _pt else "missing"
	var s:="%.3f"%float(v)
	return s.replace(".",",") if _pt else s
func _point(v:Variant)->String:
	if v==null:return "ausente" if _pt else "missing"
	return ("; " if _pt else ", ").join([_number(v[0]),_number(v[1]),_number(v[2])])
func _present()->void:
	var data:Dictionary=Fixture.data
	var case:Dictionary=data.cases[_index]
	var r:=Checks.evaluate(data.assigned_ids,data.reference_enu_m,case.measured_enu_m)
	card.get_node("Heading").text="Sinalização opcional · Checagens 3D" if _pt else "Optional signage · 3D checkpoints"
	card.get_node("Status").text="Empresa de mapas · Semente 0 · Só prática, não HIST-04" if _pt else "Map company · Seed 0 · Practice only, not HIST-04"
	card.get_node("Rule").text="Pares adjacentes selecionados · Distância 3D · Limite de RMSE: 0,15 m." if _pt else "Adjacent selected pairs · 3D distance · RMSE limit: 0.15 m."
	card.get_node("CaseLabel").text="%d / 6 · %s"%[_index+1,NAMES[_index][int(_pt)]]
	var positions:PackedStringArray=[]
	for id:String in data.assigned_ids:
		positions.append(("%s: ref. (%s) → %s")%[id.right(2),_point(data.reference_enu_m[id]),_point(case.measured_enu_m.get(id))])
	card.get_node("Positions").text="ENU (m)\n"+"\n".join(positions)
	var rows:PackedStringArray=[]
	for pair:Dictionary in r.pairs:
		rows.append(("%s–%s: 3D %s m · horizontal %s m")%[str(pair.first).right(2),str(pair.second).right(2),_number(pair.distance_3d_m),_number(pair.horizontal_m)])
	if rows.is_empty():rows.append("Nenhum par adjacente completo." if _pt else "No complete adjacent pair.")
	card.get_node("Pairs").text="\n".join(rows)
	var status:="DADOS INSUFICIENTES" if _pt else "INSUFFICIENT DATA"
	if r.relative_status!="insufficient_data":
		status=("PASSA" if r.relative_status=="passed" else "NÃO PASSA") if _pt else ("PASSES" if r.relative_status=="passed" else "FAILS")
	var metric:=_number(r.relative_rmse_m)+(" m" if r.relative_rmse_m!=null else "")
	card.get_node("Result").text="RMSE 3D %s · %s"%[metric,status]
	card.get_node("Result").modulate=Color("#9be2b3") if r.relative_status=="passed" else Color("#efb08d")
	var horizontal:=_number(r.horizontal_diagnostic_rmse_m)+(" m" if r.horizontal_diagnostic_rmse_m!=null else "")
	card.get_node("Diagnostic").text=("Diagnóstico horizontal: %s · Não decide a aprovação." if _pt else "Horizontal diagnostic: %s · Not an acceptance metric.")%horizontal
	card.get_node("Coverage").text=("Três placas presentes." if _pt else "All three signs present.") if r.all_assigned_present else ("Inventário incompleto." if _pt else "Incomplete inventory.")
	card.get_node("Limit").text=("Condições da prática atendidas se os demais critérios passarem." if _pt else "Practice conditions pass if the other gates pass.") if r.review_pass_if_other_gates_pass else ("Condições da prática não atendidas." if _pt else "Practice conditions fail.")
	card.get_node("Options/Case").text="Próximo caso" if _pt else "Next case"
	card.get_node("Options/Language").text="English" if _pt else "Português"
	card.get_node("Back").text="Voltar ao briefing" if _pt else "Back to briefing"
func _leave()->void:
	get_tree().change_scene_to_file(RETURN)
func _unhandled_input(event:InputEvent)->void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled();_leave()
