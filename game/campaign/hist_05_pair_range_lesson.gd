extends Control
## Synthetic geometry comparison. No photos, lane clock, campaign data or mission state.

const Camera := preload("res://science/camera_kernel.gd")
const Fixture := preload("res://campaign/hist05_pair_range_inputs.json")
@onready var _card: VBoxContainer = $Center/Content
var _pt := false
var _revealed := false


static func replay() -> Array[Dictionary]:
	var data: Dictionary = Fixture.data
	var rays := {}
	for shot: Dictionary in data.shots:
		var a := deg_to_rad(shot.bearing_deg)
		var b := deg_to_rad(shot.bearing_deg + shot.pointing_perturbation_deg)
		rays[shot.id] = {"origin": [shot.range_m * sin(a), -shot.range_m * cos(a), 0.0],
			"direction": [-sin(b), cos(b), 0.0]}
	var rows: Array[Dictionary] = []
	for pair: Array in [["A", "B"], ["A", "C"], ["B", "C"]]:
		var first: Dictionary = rays[pair[0]]
		var second: Dictionary = rays[pair[1]]
		var solved := Camera.triangulate(first, second, data.maximum_forward_ray_distance_m)
		if not solved.has("enu_m"):
			return []
		var a: Array = first.direction
		var b: Array = second.direction
		var angle := rad_to_deg(acos(clampf(absf(a[0] * b[0] + a[1] * b[1]), 0.0, 1.0)))
		# Truth is withheld from the solver. Only this educational check uses it.
		var squared := 0.0
		for i in 3:
			squared += pow(solved.enu_m[i] - data.truth_enu_m[i], 2)
		rows.append({"ids": pair, "acute_angle_deg": angle, "estimated_enu_m": solved.enu_m,
			"ray_separation_m": solved.ray_separation_m, "held_out_error_m": sqrt(squared)})
	return rows


func _ready() -> void:
	_card.get_node("Options/Reveal").pressed.connect(_toggle_reveal)
	_card.get_node("Options/Language").pressed.connect(_toggle_language)
	_card.get_node("Back").pressed.connect(_leave)
	_card.get_node("Options/Reveal").grab_focus()
	_present()


func _toggle_reveal() -> void:
	_revealed = not _revealed
	_present()


func _toggle_language() -> void:
	_pt = not _pt
	_present()


func _number(value: float, pattern: String) -> String:
	var shown := pattern % value
	return shown.replace(".", ",") if _pt else shown


func _present() -> void:
	_card.get_node("Heading").text = "HIST-05 · Alcance e ângulo" if _pt else "HIST-05 · Range and angle"
	_card.get_node("Status").text = "Exercício sintético · Sem progresso de campanha" if _pt else "Synthetic worksheet · No campaign progress"
	_card.get_node("Setup").text = "Alvo em (0,0,0) ENU. A e B estão a 10 m; C a 100 m. Cada direção tem erro de 0,1°. Os três pares passam pelos limites de ângulo agudo de 5°, raios à frente e alcance de 250 m." if _pt else "Target at (0,0,0) ENU. A and B are 10 m away; C is 100 m away. Each direction has 0.1° pointing error. All three pairs pass the 5° acute-angle, forward-ray and 250 m range bounds."
	_card.get_node("Prompt").text = "Qual par dá a posição mais próxima do alvo independente?" if _pt else "Which pair gives the position closest to the independent target?"
	var rows := replay()
	for i in rows.size():
		var row: Dictionary = rows[i]
		var value := "%s + %s   ·   %s°" % [row.ids[0], row.ids[1], _number(row.acute_angle_deg, "%.1f")]
		if _revealed:
			value += ("   ·   separação %s m   ·   erro %s m" if _pt else "   ·   separation %s m   ·   error %s m") % [
				_number(row.ray_separation_m, "%.3f"), _number(row.held_out_error_m, "%.3f")]
		_card.get_node("Pair%d" % i).text = value
	_card.get_node("Limit").text = ("Um ângulo maior e separação nula podem produzir uma posição pior. Use verdade independente. Não há nova regra de seleção ou aprovação." if _pt else "A wider angle and zero separation can still give a worse position. Use independent truth. No new pair-ranking or mission gate.") if _revealed else ("Compare os ângulos antes de revelar os erros." if _pt else "Compare the angles before revealing the errors.")
	_card.get_node("Options/Reveal").text = ("Ocultar erros" if _revealed else "Revelar erros") if _pt else ("Hide errors" if _revealed else "Reveal errors")
	_card.get_node("Options/Language").text = "English" if _pt else "Português"
	_card.get_node("Back").text = "Voltar ao briefing" if _pt else "Back to briefing"


func _leave() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_05_reference_briefing.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()
