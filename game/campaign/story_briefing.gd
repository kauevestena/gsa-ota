extends Control

@onready var _back: Button = $Center/Content/Back


func _ready() -> void:
	_back.pressed.connect(_leave)
	_back.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file("res://Title.tscn")
