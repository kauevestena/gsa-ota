extends SceneTree

const Card = preload("res://street/survey_status_card.gd")
const SHORT := "QA complete
Area 12/12
Ready to deliver
Enter  Deliver"
const EXTENDED := "A
B
C
D
E"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var leaf := Control.new()
	root.add_child(leaf)
	leaf.size = Vector2(960,540)
	var actual := Card.new()
	leaf.add_child(actual)
	var oracle := Label.new()
	oracle.add_theme_font_size_override("font_size",15)
	oracle.add_theme_color_override("font_color",Color("#eee8d8"))
	oracle.add_theme_stylebox_override("normal",actual._plate)
	leaf.add_child(oracle)
	oracle.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	for dimensions in [Vector2(960.0,540.0),Vector2(1280.0,720.0),Vector2(704.0,396.0)]:
		leaf.size = dimensions
		for message in [SHORT,EXTENDED,SHORT,SHORT]:
			var reverse: bool = message==SHORT and actual.text==SHORT and not actual.is_layout_rtl()
			actual.layout_direction = Control.LAYOUT_DIRECTION_RTL if reverse else Control.LAYOUT_DIRECTION_LTR
			oracle.layout_direction = actual.layout_direction
			actual.show_status(message)
			await process_frame
			oracle.text = message
			var measured := oracle.get_combined_minimum_size()
			oracle.offset_left = 16.0
			oracle.offset_right = 16.0+measured.x
			oracle.offset_top = -12.0-measured.y
			oracle.offset_bottom = -12.0
			await process_frame
			assert(actual.text==oracle.text)
			assert(actual.position.is_equal_approx(oracle.position) and actual.size.is_equal_approx(oracle.size))
			var fallback := actual._fallback
			assert((fallback != null and fallback.visible)==(reverse or message==EXTENDED))
			print("HUD_LAYOUT ",dimensions," ",reverse," ",message==EXTENDED," ",actual.position," ",actual.size)
	print("GSA_OTA_SURVEY_STATUS_LAYOUT_PASS")
	quit()
