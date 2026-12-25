extends Control
## Fictional original coordinates only. Not a world map, pickup or reward.
const C := preload("res://campaign/original_collectible_coordinates.gd")
const BACK := "res://campaign/regional_landmark_notes.tscn"
const LANDMARKS := [
	["landmark_old_center_zero_stone","Zero Stone of São Datum","Marco Zero de São Datum"],
	["landmark_old_center_clock_tower","Old Commerce Clock Bench","Referência do Relógio do Comércio"],
	["landmark_port_customs_pillar","Customs Wharf Pillar","Pilar da Alfândega do Porto"],
	["landmark_port_lighthouse_bench","Harbor Breakwater Mark","Marco do Quebra-Mar Portuário"],
	["landmark_waterfront_tide_gauge","Waterfront Tide Gauge Reference","Referência do Marégrafo da Orla"],
	["landmark_waterfront_promenade_obelisk","Promenade Geodetic Obelisk","Obelisco Geodésico do Calçadão"],
	["landmark_hills_triangulation_beacon","Serra Triangulation Beacon","Farol de Triangulação da Serra"],
	["landmark_hills_viaduct_monolith","Viaduct Control Monolith","Monólito de Controle do Viaduto"]]
const CARDS := [
	["card_mercator","Mercator","Mercator"],["card_robinson","Robinson","Robinson"],
	["card_gall_peters","Gall-Peters","Gall-Peters"],["card_utm","UTM Transverse Mercator","UTM Transversa de Mercator"],
	["card_lambert","Lambert Conformal Conic","Cônica Conforme de Lambert"],["card_stereographic","Stereographic","Estereográfica"]]
const TEXT := [
	["Original collectible coordinates", "Fictional SAO_DATUM_LOCAL_V1 · E/N/U metres from (500000, 7400000, 100). Not GPS, UTM, or world locations.",
		"Landmarks","Cards","Egg candidates","Português","Day index","Original MVP active","Unavailable in original MVP","Original card; 0 Coords",
		"Candidate","Day 7 repeats day 0 positions, not IDs. No accessibility, occupation, pickup or reward is implied.","Back to regional notes","Reference unavailable."],
	["Coordenadas dos colecionáveis originais","SAO_DATUM_LOCAL_V1 fictício · E/N/U em metros desde (500000, 7400000, 100). Não são GPS, UTM ou posições no mundo.",
		"Marcos","Cartas","Candidatos a ovos","English","Dia original","Ativo no MVP original","Indisponível no MVP original","Carta original; 0 Coords",
		"Candidato","O dia 7 repete as posições do dia 0, não os IDs. Não comprova acesso, ocupação, coleta ou recompensa.","Voltar aos marcos regionais","Referência indisponível."]]
var _locale := 0
var _kind := 0
var _day := 0
@onready var panel: VBoxContainer = $Center/Content


func _ready() -> void:
	panel.get_node("Tabs/Landmarks").pressed.connect(_select.bind(0))
	panel.get_node("Tabs/Cards").pressed.connect(_select.bind(1))
	panel.get_node("Tabs/Eggs").pressed.connect(_select.bind(2))
	panel.get_node("Tabs/Language").pressed.connect(_language)
	panel.get_node("Day/Index").value_changed.connect(_change_day)
	panel.get_node("Back").pressed.connect(_leave)
	panel.get_node("Back").grab_focus()
	_present()


func _select(kind: int) -> void:
	_kind = kind
	_present()


func _language() -> void:
	_locale = 1 - _locale
	_present()


func _change_day(value: float) -> void:
	_day = int(value)
	_present()


func _offset(row: Dictionary) -> String:
	var p: PackedFloat64Array = row.position_enu_m
	var line := "E %+.1f / N %+.1f / U %+.1f m" % [p[0]-C.ORIGIN[0],p[1]-C.ORIGIN[1],p[2]-C.ORIGIN[2]]
	return line.replace(".",",") if _locale == 1 else line


func _rows() -> Array[String]:
	var rows: Array[String] = []
	var words: Array = TEXT[_locale]
	if _kind == 2:
		for slot in 5:
			var row := C.egg(_day, slot)
			if row.is_empty(): return []
			rows.append("%s · %s · %s %d" % [row.id,_offset(row),words[10],row.candidate_index])
	else:
		for entry: Array in (LANDMARKS if _kind == 0 else CARDS):
			var row := C.landmark(entry[0]) if _kind == 0 else C.projection_card(entry[0])
			if row.is_empty(): return []
			var status: String = (words[7] if row.available_in_original_mvp else words[8]) if _kind == 0 else words[9]
			rows.append("%s · %s · %s" % [entry[_locale+1],_offset(row),status])
	return rows


func _present() -> void:
	var words: Array = TEXT[_locale]
	panel.get_node("Heading").text = words[0]
	panel.get_node("Intro").text = words[1]
	for pair: Array in [["Landmarks",2],["Cards",3],["Eggs",4],["Language",5]]:
		panel.get_node("Tabs/"+pair[0]).text = words[pair[1]]
	for i in 3:
		var tab: Button = panel.get_node("Tabs/"+["Landmarks","Cards","Eggs"][i])
		tab.set_pressed_no_signal(i == _kind)
	panel.get_node("Day").visible = _kind == 2
	panel.get_node("Day/Label").text = words[6]
	panel.get_node("Back").text = words[12]
	panel.get_node("Note").text = words[11]
	var rows := _rows()
	panel.get_node("Rows").text = words[13] if rows.is_empty() else "\n".join(rows)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BACK)
