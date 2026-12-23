extends "res://campaign/regional_landmark_notes.gd"
## The original bilingual title and summary accompany a read-only finale note.

const Catalog = preload("res://campaign/hist11_original_briefing.json")
const PORTUGUESE := {
	"Status": "Briefing original do final · Não jogável no GSA OTA",
	"Objective": "A Prefeitura pede a Elias que levante as vias contratadas para um perfil municipal do pavimento. Arnaldo conduz a proposta e a entrega.",
	"Acquisition": "Proteja um descarregamento identificado por setor: Centro Velho, Porto, Orla e Serra. Cada setor precisa da aprovação da nuvem e do perfil do pavimento no escritório.",
	"Coverage": "No modo normal, ao menos 90% das células úteis de 2 m devem atingir 20 retornos distintos por m². A área útil total também deve ter densidade média de 20 retornos por m².",
	"Vertical": "Cada um dos dois trechos de checagem independente tem seu próprio limite de RMSE de 0,050 m em relação ao plano. Cobertura densa ou aprovação no outro trecho não substitui essa checagem.",
	"Limit": "Descarregue os retornos pendentes antes de pedir a entrega no escritório. Só a aprovação conclui a campanha original. Esta consulta não inicia nem conclui a missão e não concede recompensas.",
	"Back": "Voltar às notas regionais",
	"FinalePad": "Praticar o raio de descarregamento",
	"FinaleOffice": "Praticar a revisão no escritório",
	"FinalePointView": "Prévia da visualização de pontos",
	"FinaleFieldCues": "Avisos originais de campo e escritório",
}

@onready var _card: VBoxContainer = $Center/Content
var _english := {}
var _pt := false


func _ready() -> void:
	super()
	for key: String in PORTUGUESE:
		_english[key] = _card.find_child(key, true, false).text
	_card.get_node("Practice/Language").pressed.connect(_toggle_language)
	_card.get_node("FinaleFieldCues").pressed.connect(_open_field_cues)
	_present()


func _toggle_language() -> void:
	_pt = not _pt
	_present()


func _present() -> void:
	var words: Dictionary = Catalog.data.locales["pt-BR" if _pt else "en-US"]
	_card.get_node("Heading").text = "HIST-11 · " + words.title
	_card.get_node("Summary").text = words.summary
	_card.get_node("Practice/Language").text = "English" if _pt else "Português"
	for key: String in PORTUGUESE:
		_card.find_child(key, true, false).text = PORTUGUESE[key] if _pt else _english[key]


func _open_field_cues() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_11_field_cue_archive.tscn")
