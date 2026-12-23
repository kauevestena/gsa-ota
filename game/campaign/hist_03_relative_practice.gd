extends Control
## Fictional shared coordinate pairs. Never reads a survey or campaign save.
const Checks=preload("res://science/sidewalk_relative_checks.gd")
const Fixture=preload("res://campaign/hist03_relative_cases.json")
const BOARD:="res://campaign/university_offer_board.tscn"
const CASE_NAMES:=[
	["Common translation","Translação comum"],
	["At the inclusive limit","No limite inclusivo"],
	["Reversed curb height","Altura do meio-fio invertida"],
	["One endpoint missing","Um ponto ausente"],
	["No complete pair","Nenhum par completo"],
]
const CASE_NOTES:=[
	["The same translation shifts all three points. Both relative measurements stay unchanged.","A mesma translação desloca os três pontos. As duas medidas relativas permanecem iguais."],
	["Both measurements differ by 0.20 m. The original inclusive limit passes.","As duas medidas diferem em 0,20 m. O limite inclusivo original é atendido."],
	["The curb is estimated below the road foot: signed error −0.30 m; width is unchanged.","O meio-fio foi estimado abaixo da base: erro com sinal de −0,30 m; a largura não muda."],
	["The width remains measurable. The absent foot removes only the curb-height pair.","A largura ainda pode ser medida. A base ausente elimina apenas o par de altura."],
	["Without a complete pair, no relative RMSE can be reported.","Sem um par completo, não há RMSE relativo a informar."],
]
@onready var card:VBoxContainer=$Center/Content
var _case_index:=0
var _pt:=false

func _ready()->void:
	card.get_node("Options/Case").pressed.connect(_next)
	card.get_node("Options/Language").pressed.connect(_language)
	card.get_node("Back").pressed.connect(_leave)
	card.get_node("Options/Case").grab_focus()
	_present()

func _next()->void:
	_case_index=(_case_index+1)%Fixture.data.cases.size()
	_present()

func _language()->void:
	_pt=not _pt
	_present()

func _number(value:Variant,decimals:int)->String:
	if value==null:return "ausente" if _pt else "missing"
	var s: String=("%."+str(decimals)+"f")%float(value)
	return s.replace(".",",") if _pt else s

func _measurements(points:Dictionary)->Array:
	var result:Array=[]
	for pair:Dictionary in Fixture.data.pairs:
		var first:Variant=points.get(pair["from"])
		var second:Variant=points.get(pair["to"])
		result.append(Checks._measure(first,second,pair.measure) if first!=null and second!=null else null)
	return result

func _present()->void:
	var data:Dictionary=Fixture.data
	var example:Dictionary=data.cases[_case_index]
	var result:=Checks.evaluate(data.reference_enu_m,example.measured_enu_m,data.pairs)
	var reference:=_measurements(data.reference_enu_m)
	var measured:=_measurements(example.measured_enu_m)
	var language:=1 if _pt else 0
	card.get_node("Heading").text="HIST-03 · Checagens relativas" if _pt else "HIST-03 · Relative checkpoints"
	card.get_node("Status").text="Exercício de referência · Sem progresso de campanha" if _pt else "Reference exercise · No campaign progress"
	card.get_node("Rule").text=("Largura = distância horizontal. Altura do meio-fio = diferença de altura com sinal. Limite de RMSE relativo: 0,20 m." if _pt else "Width = horizontal distance. Curb height = signed height difference. Relative RMSE limit: 0.20 m.")
	card.get_node("CaseLabel").text="%d / 5 · %s"%[_case_index+1,CASE_NAMES[_case_index][language]]
	card.get_node("Width").text=("Largura: referência %s m · medida %s" if _pt else "Width: reference %s m · measured %s")%[_number(reference[0],2),_number(measured[0],2)+(" m" if measured[0]!=null else "")]
	card.get_node("Height").text=("Altura: referência %s m · medida %s" if _pt else "Curb height: reference %s m · measured %s")%[_number(reference[1],2),_number(measured[1],2)+(" m" if measured[1]!=null else "")]
	var verdict: String
	if result.state=="insufficient_data":
		verdict="DADOS INSUFICIENTES" if _pt else "INSUFFICIENT DATA"
	else:
		verdict=("PASSA" if result.state=="passed" else "NÃO PASSA") if _pt else ("PASSES" if result.state=="passed" else "FAILS")
	var metric:="RMSE"
	var value:=_number(result.relative_rmse_m,3)+(" m" if result.relative_rmse_m!=null else "")
	card.get_node("Result").text="%s %s · %s"%[metric,value,verdict]
	card.get_node("Result").modulate=Color("#9be2b3") if result.state=="passed" else Color("#efb08d")
	card.get_node("Note").text=("%d par(es) avaliados. " if _pt else "%d pair(s) evaluated. ")%result.evaluated_pairs+CASE_NOTES[_case_index][language]
	card.get_node("Limit").text=("Pontos de checagem ficam fora do ajuste. Passar nesta métrica não substitui o inventário de oito segmentos ou as demais exigências." if _pt else "Keep checkpoints out of adjustment. Passing this metric does not replace the eight-segment inventory or other delivery checks.")
	card.get_node("Options/Case").text="Próximo caso" if _pt else "Next case"
	card.get_node("Options/Language").text="English" if _pt else "Português"
	card.get_node("Back").text="Voltar à Universidade" if _pt else "Back to University"

func _leave()->void:
	get_tree().change_scene_to_file(BOARD)

func _unhandled_input(event:InputEvent)->void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()
