extends "res://campaign/regional_landmark_notes.gd"
## Demonstrate recovery from an already recorded observation, with no live sensor.
const Ranges := preload("res://science/hist08_rain_ranges.gd")


func _ready() -> void:
	super._ready()
	var demo: Button = $Center/Content/Recover
	demo.pressed.connect(_recover)
	demo.grab_focus()
	var packet := Ranges.reference_packet()
	var station: int = packet.station
	var point := Ranges.origin(station)
	$Center/Content/Record.text = "Range origin %d: E %.0f / N %.1f / U %.0f m\n%s\n%s" % [
		station,point[0],point[1],point[2],_line("Front",packet.front),_line("Rear",packet.rear)]
	$Center/Content/Rule.text = "31 origins at 10 m spacing. At exact midpoints, choose even: E 501355 uses %d; E 501365 uses %d." % [
		Ranges.station_at(501355.0),Ranges.station_at(501365.0)]


func _line(name: String, data: Dictionary) -> String:
	return "%s antenna: %.3f / %.3f / %.3f / %.3f m" % [
		name, data.origin, data.east, data.north, data.up]


func _recover() -> void:
	var result := Ranges.solve(Ranges.reference_packet(),7.0)
	if result.is_empty():
		$Center/Content/Result.text = "Recorded ranges rejected."
		return
	var point: PackedFloat64Array = result.position_enu_m
	$Center/Content/Result.text = "Recovered E %.3f / N %.3f / U %.3f m\nHeading %.2f° from east. No capture pose used." % [
		point[0],point[1],point[2],rad_to_deg(result.heading_rad)]
