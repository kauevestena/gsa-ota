extends Control
# Optional catalog text only. Never opens a job, reads a save, or awards a visit.


func _ready() -> void:
	var back: Button = $Center/Content/Back
	back.pressed.connect(_leave)
	back.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file("res://campaign/story_briefing.tscn")
