extends Control
## Optional prepared replay of original F18. No campaign clock, saved claim or live payout.
const SOURCE := "res://campaign/golden_egg_ledger_cases.json"
const BACK := "res://campaign/story_briefing.tscn"
const ORIGINAL := "bb4b6fc15fde66c893e6b1059a47b3425388e0f4"
const QUESTIONS := [
	[1, "A temporary closure blocks the day 3 egg. Would picking it up now pay?",
		"O ovo do dia 3 está atrás de uma interdição temporária. A tentativa agora renderia Coords?",
		"The egg stays unclaimed and still appears in the list.",
		"O ovo continua na lista e ainda não foi coletado."],
	[3, "The site has reopened. What would the first pickup of that same egg pay?",
		"O local foi reaberto. Quanto renderia a primeira coleta do mesmo ovo?",
		"The site reopening kept the same egg ID. It pays once when first collected.",
		"A reabertura não mudou o ID. Só a primeira coleta dá recompensa."],
	[6, "After reloading the save, what would picking up that same ID again pay?",
		"Após recarregar o jogo, quanto renderia tentar coletar o mesmo ID?",
		"The saved claim removes the egg from the list and prevents another payout.",
		"A coleta salva remove o ovo da lista e não deixa a recompensa se repetir."],
	[8, "Day 4 offers a new egg in the same slot. What would the first pickup pay?",
		"No dia 4 há outro ovo na mesma posição da lista. Quanto renderia a primeira coleta?",
		"The day is part of the ID. This is a new egg; repeating this day's pickup pays zero.",
		"O dia faz parte do ID. É um novo ovo; repetir a coleta no mesmo dia não rende nada."],
]
const WORDS := [
	["São Datum · Golden Egg practice", "Português", "Previous", "Next", "Back to Story",
		"Practice only. No egg is placed, no clock or save changes, and no Coords are awarded.",
		"Example %d of %d", "You chose correctly. ", "Not quite. ", "Example result: %d Coords. ",
		"Golden Egg practice unavailable."],
	["São Datum · Exercício dos ovos dourados", "English", "Anterior", "Próximo", "Voltar à história",
		"Exercício simulado. Não coloca ovos, altera o relógio, salva progresso nem concede Coords.",
		"Exemplo %d de %d", "Resposta correta. ", "Não é bem assim. ", "Resultado do exemplo: %d Coords. ",
		"Exercício dos ovos dourados indisponível."],
]

@onready var _card := $Center/Content
var _language := 0
var _selected := 0
var _answers: Dictionary = {}
var _fixture: Dictionary = {}
var _replay: Array[Dictionary] = []


static func _egg(day: int, slot: int) -> String:
	return "egg_day_%03d_slot_%02d" % [day, slot]


static func evaluate(data: Dictionary) -> Array[Dictionary]:
	# Replay only the ten prepared, typed inputs. None are a player's values.
	var results: Array[Dictionary] = []
	if data.get("schema_version") != "0.1.0" or data.get("scope") != "original_prepared_golden_egg_ledger" \
			or data.get("source_revision") != ORIGINAL or not data.get("rules") is Dictionary \
			or not data.get("cases") is Array or data.cases.size() != 10:
		return results
	var rules: Dictionary = data.rules
	if rules.get("slots_per_day") != 5 or rules.get("reward_coords") != 10 or rules.get("initial_balance_coords") != 100:
		return results
	var claims: Dictionary = {}
	var balance := int(rules.initial_balance_coords)
	for step: Variant in data.cases:
		if not step is Dictionary or not step.get("id") is String:
			return []
		var outcome := {"id": step.id}
		if step.get("op") == "reload":
			claims = claims.duplicate()
			var ids := claims.keys()
			ids.sort()
			outcome.claimed_ids = ids
		else:
			var day = step.get("day_index")
			if not (day is int or day is float) or (day != 3 and day != 4):
				return []
			match step.get("op"):
				"list":
					if not step.get("blocked_slots") is Array:
						return []
					var visible_ids: Array[String] = []
					var blocked_ids: Array[String] = []
					for slot in int(rules.slots_per_day):
						var id := _egg(int(day), slot)
						if not claims.has(id):
							visible_ids.append(id)
							for blocked_slot in step.blocked_slots:
								# JSON numbers are floats; compare their values, not Variant types.
								if blocked_slot == slot:
									blocked_ids.append(id)
									break
					outcome.active_ids = visible_ids
					outcome.blocked_ids = blocked_ids
				"collect":
					var slot = step.get("slot")
					if not (slot is int or slot is float) or slot < 0 or slot > 4 \
							or int(slot) != slot or not step.get("temporarily_blocked") is bool:
						return []
					var id := _egg(int(day), int(slot))
					var blocked: bool = step.temporarily_blocked
					var duplicate := not blocked and claims.has(id)
					var payout := 0
					var reason = null
					if blocked:
						reason = "collectible.area_temporarily_blocked"
					elif duplicate:
						reason = "collectible.already_claimed"
					else:
						claims[id] = true
						payout = int(rules.reward_coords)
						balance += payout
					outcome.merge({"egg_id":id,"succeeded":not blocked,"already_claimed":duplicate,
						"reward_coords":payout,"reason":reason})
				_:
					return []
		outcome.balance_coords = balance
		results.append(outcome)
	return results


func _ready() -> void:
	_language = 1 if TranslationServer.get_locale().begins_with("pt") else 0
	_card.get_node("Back").pressed.connect(_leave)
	_card.get_node("Navigation/Previous").pressed.connect(_advance.bind(-1))
	_card.get_node("Navigation/Next").pressed.connect(_advance.bind(1))
	_card.get_node("Navigation/Language").pressed.connect(_toggle)
	_card.get_node("Answers/Zero").pressed.connect(_answer.bind(0))
	_card.get_node("Answers/Ten").pressed.connect(_answer.bind(10))
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if parsed is Dictionary:
		_fixture = parsed
		_replay = evaluate(_fixture)
		for q: Array in QUESTIONS:
			if _replay.is_empty() or _replay[q[0]].get("reward_coords", -1) < 0:
				_replay.clear()
				break
	_present()
	_card.get_node("Back" if _replay.is_empty() else "Answers/Zero").grab_focus()


func _present() -> void:
	var w: Array = WORDS[_language]
	_card.get_node("Back").text = w[4]
	_card.get_node("Heading").text = w[0] if not _replay.is_empty() else w[10]
	_card.get_node("Note").text = w[5]
	_card.get_node("Answers").visible = not _replay.is_empty()
	_card.get_node("Navigation").visible = not _replay.is_empty()
	if _replay.is_empty():
		return
	_card.get_node("Scenario").text = w[6] % [_selected + 1, QUESTIONS.size()]
	var q: Array = QUESTIONS[_selected]
	_card.get_node("Question").text = q[1 + _language]
	_card.get_node("Navigation/Previous").text = w[2]
	_card.get_node("Navigation/Next").text = w[3]
	_card.get_node("Navigation/Language").text = w[1]
	var id: int = q[0]
	var feedback: Label = _card.get_node("Feedback")
	feedback.text = ""
	if _answers.has(id):
		var payout: int = _replay[id].reward_coords
		feedback.text = (w[7] if _answers[id] == payout else w[8]) + w[9] % payout + q[3 + _language]


func _answer(payout: int) -> void:
	if _replay.is_empty():
		return
	_answers[QUESTIONS[_selected][0]] = payout
	_present()


func _advance(step: int) -> void:
	_selected = posmod(_selected + step, QUESTIONS.size())
	_present()


func _toggle() -> void:
	_language = 1 - _language
	_present()


func _leave() -> void:
	get_tree().change_scene_to_file(BACK)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()
