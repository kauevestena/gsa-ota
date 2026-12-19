extends Control
## Read-only shared Geopédia. The teaching geoid is fictional and not a solver input.

const Frame = preload("res://science/map_frame.gd")
const STORY := "res://campaign/story_briefing.tscn"
const STRINGS := [
	[
		["São Datum Local Frame & Map Projections",
			"Invented local offsets [e, n, u]: A [%.1f, %.1f, %.1f] m; B [%.1f, %.1f, %.1f] m.",
			"Subtract the origin from logged [E, N, h] first. São Datum is fictional: it has no EPSG code or real UTM zone."],
		["Ellipsoidal (h) vs Orthometric (H) Heights",
			"Both: h = %.3f m. A: N_g = %.3f m, H = %.3f m. B: N_g = %.3f m, H = %.3f m.",
			"H = h − N_g. B is %.3f m lower in H, even though both points have the same scene-local vertical offset."],
		["Control Targets vs Independent Checkpoints",
			"Control observations contribute to the fit. Independent checks test the result after fitting.",
			"A point used as control can no longer count as an independent check. No mission reference is disclosed here."],
		["Coverage & Field vs Official QC",
			"Green on the field map is provisional. Prepared HIST-01 example: 76/80 valid cells (95%), but only 19/20 facades have valid image evidence.",
			"The 90% area gate passes. The separate required-facade gate fails. Neither check alone approves the contract."],
		["Consecutive Frame Overlap",
			"At 2 Hz, 10 m × 2 m teaching footprints overlap 70%, 60%, and 50% at 6, 8, and 10 m/s respectively.",
			"Divide the shared area by the larger footprint. Missing geometry is not zero overlap. The scooter's 60% minimum applies to required strips only."],
		["Rain and Camera Exposure",
			"In original HIST-02, accept at 22:00 and rain starts at 01:00 the next day. It does not depend on how many photos you took.",
			"Rain can make photos unusable. Slow down, try a shorter exposure, and retake blurred views. Fewer usable views can fail quality checks; rain alone does not."],
		["Previous", "Next", "Português", "Back to Story", "Reference only. No mission, reward, or progress changes."],
	],
	[
		["Frame Local de São Datum e Projeções",
			"Deslocamentos locais fictícios [e, n, u]: A [%.1f, %.1f, %.1f] m; B [%.1f, %.1f, %.1f] m.",
			"Primeiro, subtraia a origem das coordenadas [E, N, h] registradas. São Datum é fictício: não tem código EPSG nem fuso UTM real."],
		["Altitudes Elipsoidal (h) e Ortométrica (H)",
			"Nos dois pontos: h = %.3f m. A: N_g = %.3f m, H = %.3f m. B: N_g = %.3f m, H = %.3f m.",
			"H = h − N_g. B tem H %.3f m menor, mesmo com deslocamentos verticais locais iguais."],
		["Pontos de Controle vs Checkpoints Independentes",
			"As observações de controle entram no ajuste. Os pontos independentes verificam o resultado após o ajuste.",
			"Um ponto de controle não pode contar como verificação independente. Nenhuma referência da missão é revelada aqui."],
		["Cobertura de Campo vs CQ Oficial",
			"Verde no mapa de campo é provisório. Exemplo preparado de HIST-01: 76/80 células válidas (95%), mas só 19/20 fachadas têm evidência fotográfica válida.",
			"O critério de área (90%) passa. O de fachadas exigidas falha. Nenhum deles, isoladamente, aprova o contrato."],
		["Sobreposição Entre Quadros Consecutivos",
			"A 2 Hz, retângulos didáticos de 10 m × 2 m se sobrepõem em 70%, 60% e 50% a 6, 8 e 10 m/s, respectivamente.",
			"Divida a área comum pela área do maior retângulo. Geometria ausente não é sobreposição zero. O mínimo de 60% da motoneta vale só nas faixas exigidas."],
		["Chuva e Exposição da Câmera",
			"No HIST-02 original, aceite às 22:00 e a chuva começa à 01:00 do dia seguinte. Isso não depende do número de fotos.",
			"A chuva pode inutilizar fotos. Reduza a velocidade, teste uma exposição mais curta e refaça as fotos borradas. O que pode reprovar é a falta de fotos utilizáveis, não a chuva por si só."],
		["Anterior", "Próxima", "English", "Voltar à história", "Somente consulta. Não altera missões, recompensas nem progresso."],
	],
]

@onready var _panel: VBoxContainer = $Center/Content
var _topic := 0
var _language := 0


func _ready() -> void:
	_panel.get_node("Navigation/Previous").pressed.connect(_move.bind(-1))
	_panel.get_node("Navigation/Next").pressed.connect(_move.bind(1))
	_panel.get_node("Navigation/Language").pressed.connect(_toggle_language)
	_panel.get_node("Back").pressed.connect(_leave)
	_panel.get_node("Back").grab_focus()
	_present()


func _move(step: int) -> void:
	_topic = posmod(_topic + step, STRINGS[_language].size() - 1)
	_present()


func _toggle_language() -> void:
	_language = 1 - _language
	_present()


func _present() -> void:
	var pages: Array = STRINGS[_language]
	var labels: Array = pages.back()
	var row: Array = STRINGS[_language][_topic]
	var example: String = row[1]
	var explanation: String = row[2]
	if _topic < 2:
		var origin := PackedFloat64Array([500000.0, 7400000.0, 100.0])
		var a_enu := PackedFloat64Array([500000.0, 7400000.0, 112.5])
		var b_enu := PackedFloat64Array([500100.0, 7400200.0, 112.5])
		var a := Frame.to_local(a_enu, origin)
		var b := Frame.to_local(b_enu, origin)
		if _topic == 0:
			# Godot X/Y/Z is e/u/−n. Display the documented e/n/u order.
			example = example % [a.x, 0.0 - a.z, a.y, b.x, 0.0 - b.z, b.y]
		else:
			var ag := 10.0 + 0.001 * a.x - 0.0005 * a.z
			var bg := 10.0 + 0.001 * b.x - 0.0005 * b.z
			var ah := a_enu[2] - ag
			var bh := b_enu[2] - bg
			example = example % [a_enu[2], ag, ah, bg, bh]
			explanation = explanation % (ah - bh)
	_panel.get_node("Heading").text = "Geopédia · %d/%d" % [_topic + 1, pages.size() - 1]
	_panel.get_node("Card").text = row[0]
	_panel.get_node("Example").text = example
	_panel.get_node("Explanation").text = explanation
	_panel.get_node("Navigation/Previous").text = labels[0]
	_panel.get_node("Navigation/Next").text = labels[1]
	_panel.get_node("Navigation/Language").text = labels[2]
	_panel.get_node("Back").text = labels[3]
	_panel.get_node("Note").text = labels[4]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(STORY)
