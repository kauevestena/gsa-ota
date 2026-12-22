extends Control
## Prepared examples, entirely separate from live Scout and Park Sprint.
const State = preload("res://science/gimbalina_recovery.gd")
const SOURCE := "res://campaign/gimbalina_recovery_cases.json"
const RECOVERY = preload("res://campaign/gimbalina_recovery_cases.json")
const VOICE = preload("res://campaign/gimbalina_voice.json")
const BACK := "res://campaign/story_briefing.tscn"
const EN := [
	"Gimbalina recovery practice", "Corn", "Safe retreat", "Office recovery", "Português", "Back to Story",
	"Practice only. No campaign, inventory or camera changes.",
	"Corn drops stress from %d to %d. It’s still blocked at %.2f s remaining. Moving time counts toward the cooldown. Two seconds of rest lower stress from %d to %d.",
	"Rest resets the %.2f s hold to %.2f. Only a fresh %.0f consecutive seconds at maximum stress makes her retreat safely.",
	"Waiting or offering corn does not bring her back. The Office returns her unharmed at %d stress and keeps %d recorded retreat.",
	"Prepared examples unavailable.",
]
const PT := [
	"Exercício de recuperação da Gimbalina", "Milho", "Retirada segura", "Recuperação no Escritório", "English", "Voltar à história",
	"Exercício simulado. Não altera campanha, inventário nem câmera.",
	"O milho baixa o estresse de %d para %d. Ainda faltam %.2f s para poder dar milho; o tempo em movimento conta. Dois segundos de repouso baixam o estresse de %d para %d.",
	"O repouso zera a contagem de %.2f s (vai a %.2f). Ela só se afasta em segurança após %.0f segundos consecutivos de estresse máximo.",
	"Esperar ou oferecer milho não a traz de volta. No Escritório ela volta ilesa, com estresse %d, e o histórico mantém %d afastamento.",
	"Exemplos indisponíveis.",
]

var _portuguese := false
var _show_subtitle := false
var _section := 0
var _results: Dictionary = {}
@onready var _content := $Center/Content


static func replay(suite: Dictionary) -> Dictionary:
	if suite.get("scope") != "original_prepared_gimbalina_recovery" or suite.get("schema_version") != "0.1.0" \
			or suite.get("original_revision") != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" \
			or not suite.get("cases") is Array or suite.cases.size() != 2:
		return {}
	var results := {}
	for trial: Variant in suite.cases:
		if not trial is Dictionary or not trial.get("initial") is Dictionary or not trial.get("steps") is Array:
			return {}
		var initial := State.restore(trial.initial)
		if initial.is_empty() or results.has(trial.get("id")):
			return {}
		var state := initial
		var rows := {}
		for event: Variant in trial.steps:
			if not event is Dictionary or not event.get("id") is String or rows.has(event.id):
				return {}
			state = State.restore(state) if event.get("op") == "restore" else State.step(state, event)
			if state.is_empty():
				return {}
			rows[event.id] = state
		results[trial.get("id")] = rows
	return results


func _ready() -> void:
	_portuguese = TranslationServer.get_locale().begins_with("pt")
	var suite: Variant = RECOVERY.data
	if suite is Dictionary:
		_results = replay(suite)
	for i in 3:
		_content.get_node("Options").get_child(i).pressed.connect(_choose.bind(i))
	_content.get_node("SubtitleToggle").pressed.connect(_toggle_subtitle)
	_content.get_node("Language").pressed.connect(_language)
	_content.get_node("Back").pressed.connect(_leave)
	_content.get_node("Options/Corn").grab_focus()
	_render()


func _choose(value: int) -> void:
	_section = value
	_render()


func _toggle_subtitle() -> void:
	_show_subtitle = not _show_subtitle
	_render()


func _language() -> void:
	_portuguese = not _portuguese
	_render()


func _render() -> void:
	var copy := PT if _portuguese else EN
	_content.get_node("Heading").text = copy[0]
	for i in 3:
		_content.get_node("Options").get_child(i).text = copy[i + 1]
	_content.get_node("Language").text = copy[4]
	_content.get_node("Back").text = copy[5]
	_content.get_node("Note").text = copy[6]
	var ids := [
		["ordinary-rest-and-corn", "fireworks", "first-corn", "still-in-cooldown",
			"second-corn-after-cooldown", "rest-clears-ten-stress"],
		["interrupted-hold-and-safe-return", "nearly-five", "rest-interrupts-hold", "escape-at-exact-five"],
		["interrupted-hold-and-safe-return", "office-returns-unharmed-and-keeps-count"],
	]
	var row: Array = ids[_section]
	var steps: Dictionary = _results.get(row[0], {})
	var text: String = copy[10]
	if row.slice(1).all(func(id: String) -> bool: return steps.has(id)):
		match _section:
			0:
				text = copy[7] % [steps[row[1]].stress, steps[row[2]].stress, steps[row[3]].cooldown_s,
					steps[row[4]].stress, steps[row[5]].stress]
			1:
				text = copy[8] % [steps[row[1]].max_hold_s, steps[row[2]].max_hold_s, steps[row[3]].max_hold_s]
			2:
				text = copy[9] % [steps[row[1]].stress, steps[row[1]].retreat_count]
	_content.get_node("Example").text = text
	var subtitle := _content.get_node("Subtitle") as Label
	var toggle := _content.get_node("SubtitleToggle") as Button
	subtitle.visible = _show_subtitle
	if _portuguese:
		toggle.text = "Ocultar legenda original" if _show_subtitle else "Ler legenda original"
		subtitle.text = "Roteiro original após o milho (somente leitura)\nGimbalina: " + VOICE.data.cue.text["pt-BR"]
	else:
		toggle.text = "Hide original subtitle" if _show_subtitle else "Read original subtitle"
		subtitle.text = "Original script after a corn treat (read-only)\nGimbalina: " + VOICE.data.cue.text["en-US"]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BACK)
