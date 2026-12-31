extends "res://campaign/regional_landmark_notes.gd"
## An optional transcript. The retained mission overview and science are separate.

const Catalog = preload("res://campaign/hist04_original_voices.json")
const CUE_FIELDS := ["Proposal", "Preparation", "Discovery", "Correction"]
const LOCALES := ["en-US", "pt-BR"]
const SPEAKERS := {
	"eng_arnaldo": ["Engineer Arnaldo", "Engenheiro Arnaldo"],
	"dona_clara": ["Dona Clara", "Dona Clara"],
	"inspetora_bia": ["Inspector Bia", "Inspetora Bia"],
}
const ARCHIVE := [
	["HIST-04 · Avenue Traffic Signs", "City Hall · Original dialogue only · Not playable in GSA OTA",
		"No contract, independent check coordinates, or progress is issued here.", "Show field briefing", "Português", "Back to Story briefing"],
	["HIST-04 · Placas da avenida", "Prefeitura · Apenas falas originais · Não jogável no GSA OTA",
		"Não dá início ao contrato, não revela coordenadas de checagem nem altera o progresso.", "Mostrar briefing de campo", "English", "Voltar ao briefing"],
]

@onready var _card: VBoxContainer = $Center/Content
var _archive := false
var _language := 0
var _field_brief := {}


func _ready() -> void:
	super()
	for key: String in ["Heading", "Status", "Limit", "Back"] + CUE_FIELDS:
		_field_brief[key] = _card.get_node(key).text
	$Center/Content/ArchiveOptions/Original.pressed.connect(_toggle_archive)
	$Center/Content/ArchiveOptions/Language.pressed.connect(_toggle_language)
	$Center/Content/ArchiveOptions/OptionalSignPairs.pressed.connect(_open_briefing.bind("res://campaign/optional_sign_pair_practice.tscn"))


func _toggle_archive() -> void:
	_archive = not _archive
	_present()


func _toggle_language() -> void:
	_language = 1 - _language
	_present()


func _present() -> void:
	var opts := $Center/Content/ArchiveOptions
	opts.get_node("Language").visible = _archive
	opts.get_node("OptionalSignPairs").visible = not _archive
	_card.get_node("Delivery").visible = not _archive
	if not _archive:
		for key: String in _field_brief:
			_card.get_node(key).text = _field_brief[key]
		opts.get_node("Original").text = "Read original dialogue"
		return
	var words: Array = ARCHIVE[_language]
	var locale: String = LOCALES[_language]
	_card.get_node("Heading").text = words[0]
	_card.get_node("Status").text = words[1]
	_card.get_node("Limit").text = words[2]
	opts.get_node("Original").text = words[3]
	opts.get_node("Language").text = words[4]
	_card.get_node("Back").text = words[5]
	var i := 0
	for row: Dictionary in Catalog.data.beats:
		# The survey has not been played here. Never render the earned line.
		if row.previewable and i < CUE_FIELDS.size():
			_card.get_node(CUE_FIELDS[i]).text = "%s: %s" % [SPEAKERS[row.speaker_id][_language], row.text[locale]]
			i += 1
