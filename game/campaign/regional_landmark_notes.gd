extends Control
# Read-only campaign reference. Never opens a job, reads a save, or awards a visit.

const BUS_BRIEFING := "res://campaign/hist_05_reference_briefing.tscn"
@export_file("*.tscn") var back_path := "res://campaign/story_briefing.tscn"


func _ready() -> void:
	var back: Button = $Center/Content/Back
	back.pressed.connect(_leave)
	back.grab_focus()
	var bus: Button = get_node_or_null("Center/Content/BusBriefing")
	if bus != null:
		bus.pressed.connect(_open_bus_briefing)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(back_path)


func _open_bus_briefing() -> void:
	get_tree().change_scene_to_file(BUS_BRIEFING)
