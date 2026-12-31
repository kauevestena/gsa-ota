extends "res://campaign/regional_landmark_notes.gd"
## Preserve the three previewable original lines, not live QC or progression.

const Catalog = preload("res://campaign/hist01_original_voices.json")
const Briefing = preload("res://campaign/hist01_original_briefing.json")
const Procedure = preload("res://campaign/hist01_original_tutorial_labels.json")
const LOCALES := ["en-US", "pt-BR"]
const FIELDS := ["Proposal", "Preparation", "Discovery"]
const SPEAKERS := {
	"dona_clara": ["Dona Clara", "Dona Clara"],
	"eng_arnaldo": ["Engineer Arnaldo", "Engenheiro Arnaldo"],
}
const PAGE := [
	["City Hall · Original dialogue", "Reading does not accept or deliver the job, unlock anything, or reveal independent checkpoint locations.", "Português", "Back to Story briefing"],
	["Prefeitura · Falas originais", "A consulta não aceita nem entrega o trabalho, não desbloqueia nada nem revela a localização dos pontos de checagem.", "English", "Voltar ao briefing"],
]

const PROCEDURE_WORDS := [
	["Original tutorial steps", "Original dialogue", "City Hall · Original tutorial steps", "Guidance only. Reading does not start the job, declare a QC problem, or award payment."],
	["Passos do tutorial original", "Falas originais", "Prefeitura · Passos do tutorial original", "Apenas orientação. A consulta não inicia o trabalho, não aponta falha de CQ nem concede pagamento."],
]

var _language := 0
var _procedure := false
@onready var _card: VBoxContainer = $Center/Content


func _ready() -> void:
	super()
	_card.get_node("Language").pressed.connect(_toggle_language)
	_card.get_node("Procedure").pressed.connect(_toggle_procedure)
	_present()


func _toggle_language() -> void:
	_language = 1 - _language
	_present()


func _toggle_procedure() -> void:
	_procedure = not _procedure
	_present()


func _present() -> void:
	var words: Array = PAGE[_language]
	for i in words.size():
		_card.get_node(["Status", "Limit", "Language", "Back"][i]).text = words[i]
	var briefing: Dictionary = Briefing.data.locales[LOCALES[_language]]
	_card.get_node("Heading").text = "HIST-01 · " + briefing.title
	_card.get_node("Summary").text = briefing.summary
	_card.get_node("Summary").visible = not _procedure
	_card.get_node("ProcedureFinish").visible = _procedure
	var procedure_words: Array = PROCEDURE_WORDS[_language]
	_card.get_node("Procedure").text = procedure_words[int(_procedure)]
	if _procedure:
		_card.get_node("Status").text = procedure_words[2]
		_card.get_node("Limit").text = procedure_words[3]
		var fields := FIELDS + ["ProcedureFinish"]
		for row in fields.size():
			_card.get_node(fields[row]).text = Procedure.data.steps[row].text[LOCALES[_language]]
		return
	var i := 0
	for row: Dictionary in Catalog.data.beats:
		if row.display_gate == "briefing" and i < FIELDS.size():
			_card.get_node(FIELDS[i]).text = "%s: %s" % [SPEAKERS[row.speaker_id][_language], row.text[LOCALES[_language]]]
			i += 1
