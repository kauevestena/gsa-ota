extends Control
## Original numeric occupation cases only. No placement, save, visit, or reward.
const SOURCE := "res://campaign/survey_landmark_occupation_cases.json"
const BACK := "res://campaign/regional_landmark_notes.tscn"
const NAMES := {
	"landmark_old_center_zero_stone": ["Zero Stone of São Datum", "Marco Zero de São Datum"],
	"landmark_old_center_clock_tower": ["Old Commerce Clock Bench", "Referência do Relógio do Comércio"],
	"landmark_port_customs_pillar": ["Customs Wharf Pillar", "Pilar da Alfândega do Porto"],
}
const WORDS := [
	{
		"heading": "Old Center · Landmark occupation", "locale": "Português",
		"measurement": "Horizontal distance %.4f m · Hold %.2f s",
		"repeat": "This mark was already recorded before reload.",
		"blocked": "The site is temporarily blocked.",
		"availability": "This Port mark is catalog-only in the original MVP.",
		"height": "A height difference is present; the original distance test uses E and N only.",
		"prompt": "Would the original accept this prepared attempt?",
		"yes": "Accept", "no": "Reject", "previous": "Previous", "next": "Next", "back": "Back to landmarks",
		"note": "Practice only. No real mark, save, history entry or Coords will change.",
		"right": "Correct. ", "wrong": "Not quite. ", "again": "Accepted as a repeat. The original pays no second reward.",
		"first": "Accepted. The original opens the history entry and awards 25 Coords once.",
		"locked": "Rejected. This mark is not available in the original MVP.",
		"block": "Rejected. Return after the blockage clears.",
		"far": "Rejected. The horizontal limit is 4.0 m.",
		"short": "Rejected. An eligible hold lasts at least 5.0 s.",
		"unavailable": "Landmark exercise unavailable.",
	}, {
		"heading": "Centro Velho · Ocupação de marcos", "locale": "English",
		"measurement": "Distância horizontal %.4f m · Ocupação %.2f s",
		"repeat": "Este marco já estava registrado ao reabrir o jogo.",
		"blocked": "O local está temporariamente bloqueado.",
		"availability": "No MVP original, este marco portuário aparece apenas no catálogo.",
		"height": "Há diferença de altura; o teste de distância original usa apenas E e N.",
		"prompt": "O jogo original aceitaria esta tentativa simulada?",
		"yes": "Aceitaria", "no": "Rejeitaria", "previous": "Anterior", "next": "Próxima", "back": "Voltar aos marcos",
		"note": "Exercício simulado. Não altera marcos, progresso, verbetes ou o saldo em Coords.",
		"right": "Correto. ", "wrong": "Não é bem assim. ", "again": "Aceita como repetição. O original não paga duas vezes.",
		"first": "Aceita. O original abre o verbete histórico e concede 25 Coords uma única vez.",
		"locked": "Rejeitada. O marco não está disponível no MVP original.",
		"block": "Rejeitada. Volte quando o local estiver liberado.",
		"far": "Rejeitada. O limite horizontal é 4,0 m.",
		"short": "Rejeitada. A ocupação elegível dura pelo menos 5,0 s.",
		"unavailable": "Exercício de marcos indisponível.",
	},
]
const REASONS := {
	"collectible.region_locked_until_expansion": "locked",
	"collectible.area_temporarily_blocked": "block",
	"collectible.landmark.too_far": "far",
	"collectible.landmark.occupation_too_short": "short",
	"collectible.already_claimed": "again",
}
@onready var _card: VBoxContainer = $Center/Content
var _cases: Array = []
var _rules: Dictionary = {}
var _case := 0
var _language := 0
var _answer = null


func _ready() -> void:
	_language = 1 if TranslationServer.get_locale().begins_with("pt") else 0
	_card.get_node("Answers/Yes").pressed.connect(_choose.bind(true))
	_card.get_node("Answers/No").pressed.connect(_choose.bind(false))
	_card.get_node("Navigation/Previous").pressed.connect(_advance.bind(-1))
	_card.get_node("Navigation/Next").pressed.connect(_advance.bind(1))
	_card.get_node("Navigation/Language").pressed.connect(_toggle_locale)
	_card.get_node("Back").pressed.connect(_leave)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not data is Dictionary or data.get("schema_version") != "0.1.0" \
			or data.get("scope") != "original_prepared_landmark_occupation" \
			or not data.get("cases") is Array or data.cases.size() != 9 \
			or not data.get("rules") is Dictionary:
		_show_unavailable()
		return
	_rules = data.rules
	_cases = data.cases
	for sample: Variant in _cases:
		if not sample is Dictionary or not NAMES.has(sample.get("landmark_id", "")) \
				or not sample.get("offset_enu_m") is Array or sample.offset_enu_m.size() != 3 \
				or not sample.get("previously_occupied") is Array:
			_show_unavailable()
			return
	_present()
	_card.get_node("Answers/Yes").grab_focus()


func _show_unavailable() -> void:
	_cases.clear()
	_card.get_node("Heading").text = WORDS[_language].unavailable
	_card.get_node("Answers").hide()
	_card.get_node("Navigation").hide()
	_card.get_node("Back").text = WORDS[_language].back
	_card.get_node("Back").grab_focus()


func _evaluate(sample: Dictionary) -> Dictionary:
	var enabled: Dictionary = _rules.active_entries
	var mark: String = sample.landmark_id
	var delta: Array = sample.offset_enu_m
	var distance := sqrt(float(delta[0]) * float(delta[0]) + float(delta[1]) * float(delta[1]))
	var reason = null
	if not enabled.has(mark):
		reason = "collectible.region_locked_until_expansion"
	elif sample.blocked:
		reason = "collectible.area_temporarily_blocked"
	elif distance > _rules.horizontal_radius_m:
		reason = "collectible.landmark.too_far"
	elif float(sample.occupation_s) + _rules.time_tolerance_s < _rules.minimum_hold_s:
		reason = "collectible.landmark.occupation_too_short"
	elif mark in sample.previously_occupied:
		return {"eligible": true, "duplicate": true, "reward_coords": 0,
			"reason": "collectible.already_claimed", "unlocked_entry": null}
	if reason != null:
		return {"eligible": false, "duplicate": false, "reward_coords": 0,
			"reason": reason, "unlocked_entry": null}
	return {"eligible": true, "duplicate": false, "reward_coords": int(_rules.reward_coords),
		"reason": null, "unlocked_entry": enabled[mark]}


func _present() -> void:
	var row: Dictionary = _cases[_case]
	var words: Dictionary = WORDS[_language]
	var delta: Array = row.offset_enu_m
	var distance := sqrt(float(delta[0]) * float(delta[0]) + float(delta[1]) * float(delta[1]))
	_card.get_node("Heading").text = "%s · %d/%d" % [words.heading, _case + 1, _cases.size()]
	_card.get_node("Mark").text = NAMES[row.landmark_id][_language]
	var details := [words.measurement % [distance, row.occupation_s]]
	if row.landmark_id in row.previously_occupied:
		details.append(words.repeat)
	if not _rules.active_entries.has(row.landmark_id):
		details.append(words.availability)
	if row.blocked:
		details.append(words.blocked)
	if float(delta[2]) != 0.0:
		details.append(words.height)
	_card.get_node("Data").text = "\n".join(details)
	_card.get_node("Prompt").text = words.prompt
	_card.get_node("Answers/Yes").text = words.yes
	_card.get_node("Answers/No").text = words.no
	_card.get_node("Navigation/Previous").text = words.previous
	_card.get_node("Navigation/Next").text = words.next
	_card.get_node("Navigation/Language").text = words.locale
	_card.get_node("Back").text = words.back
	_card.get_node("Note").text = words.note
	_card.get_node("Feedback").text = ""
	if _answer != null:
		var outcome := _evaluate(row)
		var result: String = "first" if outcome.reason == null else REASONS[outcome.reason]
		var prefix: String = words.right if _answer == outcome.eligible else words.wrong
		_card.get_node("Feedback").text = prefix + words[result]


func _choose(answer: bool) -> void:
	_answer = answer
	_present()


func _advance(step: int) -> void:
	_case = posmod(_case + step, _cases.size())
	_answer = null
	_present()


func _toggle_locale() -> void:
	_language = 1 - _language
	_present()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BACK)
