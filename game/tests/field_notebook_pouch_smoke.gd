extends SceneTree
const Wardrobe := preload("res://street/street_wardrobe.gd")

func _initialize() -> void:
	var tone := Wardrobe.cloth_tone(Color.WHITE, 0, true)
	var baked := Wardrobe._read_torso_template(tone, 0, true)
	var generated := Wardrobe._paint_torso(tone, 0, true)
	if baked == null or baked.get_data() != generated.get_data():
		push_error("Notebook pouch atlas does not match the shipping texture")
		quit(1)
		return
	var corner := baked.get_pixel(15, 51).get_luminance()
	var body := baked.get_pixel(24, 49).get_luminance()
	var folded_lip := baked.get_pixel(24, 37).get_luminance()
	if corner - body < 0.10 or folded_lip - body < 0.07:
		push_error("The notebook pouch reverted to square corners or a flat panel")
		quit(1)
		return
	print("GSA_OTA_FIELD_NOTEBOOK_POUCH_PASS")
	quit()
