extends Control
const Practice = preload("res://science/drainage_two_pass_practice.gd")
const Layout = preload("res://campaign/hist02_practice_layout.json")
const Passes = preload("res://campaign/hist02_practice_passes.json")
const BACK := "res://campaign/story_geopedia.tscn"

@onready var panel: VBoxContainer = $Center/Content
var practice = Practice.new()
var target := 0
var station := 0
var pt := false
var _ready_ok := false
var _buttons: Array[Button] = []


func _ready() -> void:
	if get_tree().has_meta("drainage_practice_language"):
		pt = bool(get_tree().get_meta("drainage_practice_language"))
		get_tree().remove_meta("drainage_practice_language")
	_ready_ok = practice.configure(Layout.data, Passes.data)
	if not _ready_ok:
		push_error("Invalid drainage rehearsal fixture")
		return
	var ids: Array[String] = practice.target_ids()
	for i in ids.size():
		var b := Button.new()
		b.name = "Target%02d" % (i + 1)
		b.custom_minimum_size.x = 54
		b.pressed.connect(_select_target.bind(i))
		panel.get_node("Targets").add_child(b)
		_buttons.append(b)
	panel.get_node("Stations/First").pressed.connect(_select_station.bind(0))
	panel.get_node("Stations/Opposite").pressed.connect(_select_station.bind(1))
	panel.get_node("Actions/Capture").pressed.connect(_capture)
	panel.get_node("Actions/Rejected").pressed.connect(_capture.bind(false))
	panel.get_node("Actions/Next").pressed.connect(_select_next)
	panel.get_node("Actions/Offload").pressed.connect(_offload)
	panel.get_node("Actions/Review").pressed.connect(_review)
	panel.get_node("Actions/Prune").pressed.connect(_review.bind("prune-rejected"))
	panel.get_node("Navigation/Reset").pressed.connect(_reset)
	panel.get_node("Navigation/Language").pressed.connect(_toggle_language)
	panel.get_node("Navigation/Back").pressed.connect(_back)
	_buttons[0].grab_focus()
	_present()


func _select_target(index: int) -> void:
	target = index
	_present()


func _select_next() -> void:
	target = (target + 1) % _buttons.size()
	_present()


func _select_station(index: int) -> void:
	station = index
	_present()


func _capture(qualified := true) -> void:
	practice.capture(practice.target_ids()[target], station, qualified)
	_present()


func _offload() -> void:
	practice.offload()
	_present()


func _review(recipe := "all") -> void:
	practice.review(recipe)
	_present()


func _reset() -> void:
	practice.reset()
	target = 0
	station = 0
	_present()


func _toggle_language() -> void:
	pt = not pt
	_present()


func _back() -> void:
	get_tree().set_meta("drainage_practice_return", pt)
	get_tree().change_scene_to_file(BACK)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _present() -> void:
	if not _ready_ok:
		return
	var ids := practice.target_ids()
	var state := practice.snapshot()
	panel.get_node("Heading").text = "Bueiros Perdidos · prática de duas passagens" if pt else "Lost Storm Drains · two-pass rehearsal"
	panel.get_node("Instruction").text = ("Fotografe cada alvo de duas posições separadas, descarregue e revise no Escritório. A posição da câmera é estimada; a revisão usa apenas fotos protegidas." if pt else "Photograph each target from two separated positions, offload, then review in the Office. Camera positions are estimated; review uses protected photos only.")
	panel.get_node("Scope").text = ("Fotos simuladas nítidas ou rejeitadas; sem missão, chuva, pagamento ou compra." if pt else "Prepared clear or rejected views; no mission, rain, payment or purchase.")
	var target_label: String = "Bueiro" if pt else "Drain"
	for i in _buttons.size():
		var row: Dictionary = state.rows[ids[i]]
		var marked: bool = row.pending[0] + row.pending[1] + row.protected[0] + row.protected[1] > 0
		var suffix := "✓" if state.review_current and state.reviewed and row.last_review_resolved else ("·" if marked else "○")
		_buttons[i].text = ("%02d %s" % [i+1,suffix])
		_buttons[i].tooltip_text = "%s %02d" % [target_label,i+1]
		_buttons[i].self_modulate = Color(0.77,1.0,0.85) if i == target else Color.WHITE
	var r: Dictionary = state.rows[ids[target]]
	panel.get_node("Selected").text = (("%s %02d · Foto(s) no dispositivo A/B: %d/%d · protegidas A/B: %d/%d" if pt else "%s %02d · Photos on device A/B: %d/%d · protected A/B: %d/%d") %
		[target_label,target+1,r.pending[0],r.pending[1],r.protected[0],r.protected[1]])
	panel.get_node("Stations/First").text = ("A: primeira posição (−1,5 m)" if pt else "A: first position (−1.5 m)") + (" ✓" if station == 0 else "")
	panel.get_node("Stations/Opposite").text = ("B: posição oposta (+1,5 m)" if pt else "B: opposite position (+1.5 m)") + (" ✓" if station == 1 else "")
	panel.get_node("Actions/Capture").text = "Fotografar" if pt else "Capture photo"
	panel.get_node("Actions/Next").text = "Próximo alvo" if pt else "Next target"
	panel.get_node("Actions/Offload").text = "Descarregar" if pt else "Offload"
	panel.get_node("Actions/Review").text = "Revisar todas" if pt else "Review all"
	panel.get_node("Actions/Rejected").text = "Foto rejeitada" if pt else "Rejected photo"
	panel.get_node("Actions/Prune").text = "Omitir rejeitadas" if pt else "Prune rejected"
	panel.get_node("Actions/Capture").disabled = state.remaining_capacity == 0
	panel.get_node("Actions/Rejected").disabled = state.remaining_capacity == 0
	panel.get_node("Status").text = (("Alvos fotografados %d/12 · fotos no dispositivo %d · protegidas %d" if pt else "Targets photographed %d/12 · photos on device %d · protected %d") % [state.photographed,state.pending,state.protected])
	var report: String
	if not state.reviewed:
		report = "Sem revisão ainda." if pt else "No Office review yet."
	elif not state.review_current:
		report = "Há novas fotos protegidas. Revise novamente." if pt else "New protected photos. Review again."
	else:
		report = ("Alvos reconstruídos na última revisão: %d/12." if pt else "Reconstructed targets in the last review: %d/12.") % state.resolved_at_review
		if state.resolved_at_review == 0:
			report += " Outra foto da mesma posição não cria paralaxe." if pt else " Another photo at the same position does not create parallax."
	if state.review_current and state.reviewed and not state.selection.is_empty() and state.selection.fraction != null:
		var kept: int = state.selection.selected_ids.size()
		report += ("\nSelecionadas: %d/%d utilizáveis (%.1f%%). Não aprova a missão." if pt else "\nSelected: %d/%d usable (%.1f%%). Not mission approval.") % [state.selection.valid_count, kept, 100.0 * state.selection.fraction]
	panel.get_node("Report").text = report
	panel.get_node("Capacity").text = (("Fotos restantes neste exercício: %d" if pt else "Photos remaining in this practice: %d") % state.remaining_capacity)
	panel.get_node("Navigation/Reset").text = "Reiniciar exercício" if pt else "Reset practice"
	panel.get_node("Navigation/Language").text = "English" if pt else "Português"
	panel.get_node("Navigation/Back").text = "Voltar à Geopédia" if pt else "Back to Geopédia"
