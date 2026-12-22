extends "res://campaign/regional_landmark_notes.gd"
## Preserve the three previewable original lines, not live QC or progression.

const Catalog = preload("res://campaign/hist01_original_voices.json")
const Briefing = preload("res://campaign/hist01_original_briefing.json")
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

var _language := 0
@onready var _card: VBoxContainer = $Center/Content


func _ready() -> void:
	super()
	_card.get_node("Language").pressed.connect(_toggle_language)
	_present()


func _toggle_language() -> void:
	_language = 1 - _language
	_present()


func _present() -> void:
	var words: Array = PAGE[_language]
	for i in words.size():
		_card.get_node(["Status", "Limit", "Language", "Back"][i]).text = words[i]
	var briefing: Dictionary = Briefing.data.locales[LOCALES[_language]]
	_card.get_node("Heading").text = "HIST-01 · " + briefing.title
	_card.get_node("Summary").text = briefing.summary
	var i := 0
	for row: Dictionary in Catalog.data.beats:
		if row.display_gate == "briefing" and i < FIELDS.size():
			_card.get_node(FIELDS[i]).text = "%s: %s" % [SPEAKERS[row.speaker_id][_language], row.text[LOCALES[_language]]]
			i += 1
