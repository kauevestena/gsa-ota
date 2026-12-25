extends "res://campaign/regional_landmark_notes.gd"
## Original localized text and a read-only field reference. No job or save is opened.

const Catalog = preload("res://campaign/hist05_original_briefing.json")
const PORTUGUESE := {
	"Status": "Briefing original da Prefeitura · Não jogável no GSA OTA",
	"Objective": "Mestre Bastos: A Prefeitura precisa do levantamento das seis placas azuis de pontos de ônibus nas faixas do Porto e da Orla. Use um carro equipado com câmeras panorâmicas.",
	"Acquisition": "Dona Clara: Inicialize a navegação antes de fotografar. Trabalhe das 10h até antes das 16h. A partir do aceite, recomenda-se entregar em até 30 horas de jogo; o prazo expira após 36. A faixa reabre diariamente, mas o prazo de entrega não reinicia.",
	"Technique": "Arnaldo: Faça panoramas de seis faces em posições separadas e descarregue as observações para revisão no escritório.",
	"Inventory": "Inspetora Bia: O inventário intermediário exige os seis pontos, no mínimo 90% de fotos utilizáveis dos pontos e RMSE absoluto de até 6 m nas checagens independentes. Privacidade e formato são avaliados separadamente.",
	"Limit": "Mestre Bastos: Na campanha original, a aprovação permite comprar a Kombi com 20 de reputação na Prefeitura. Este briefing não é a entrega completa do corredor e não libera nada.",
	"Back": "Voltar às notas regionais",
	"BusLayout": "Ver traçado original da faixa",
	"BusScope": "Praticar fração de imagens",
	"BusRange": "Comparar alcance e ângulo",
}

@onready var _card: VBoxContainer = $Center/Content
var _english := {}
var _pt := false

func _ready() -> void:
	super()
	for key: String in PORTUGUESE:
		_english[key] = _card.find_child(key, true, false).text
	_card.get_node("Options/Language").pressed.connect(_toggle_language)
	_card.get_node("Options/BusScope").pressed.connect(_open_briefing.bind("res://campaign/hist_05_scope_practice.tscn"))
	_card.get_node("Options/BusRange").pressed.connect(_open_briefing.bind("res://campaign/hist_05_pair_range_lesson.tscn"))
	_present()

func _toggle_language() -> void:
	_pt = not _pt
	_present()

func _present() -> void:
	var words: Dictionary = Catalog.data.locales["pt-BR" if _pt else "en-US"]
	_card.get_node("Heading").text = "HIST-05 · " + words.title
	_card.get_node("Summary").text = words.summary
	_card.get_node("Options/Language").text = "English" if _pt else "Português"
	for key: String in PORTUGUESE:
		_card.find_child(key, true, false).text = PORTUGUESE[key] if _pt else _english[key]

