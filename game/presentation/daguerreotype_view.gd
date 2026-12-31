extends CanvasLayer
## Presentation only. A Street HUD drawn above this is never part of the mask.
const Effect = preload("res://presentation/daguerreotype_view.gdshader")

var sepia_enabled := false
var dither_enabled := false
var _overlay: ColorRect
var _material: ShaderMaterial

func _ready() -> void:
	layer = 0
	process_mode = Node.PROCESS_MODE_DISABLED

func set_style(sepia: bool, dither: bool) -> void:
	sepia_enabled = sepia
	dither_enabled = dither
	if not (sepia or dither) and _overlay == null:
		return
	if _overlay == null:
		_material = ShaderMaterial.new()
		_material.shader = Effect
		_overlay = ColorRect.new()
		_overlay.name = "DaguerreotypeDisplayOverlay"
		_overlay.material = _material
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.focus_mode = Control.FOCUS_NONE
		_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_overlay)
	_material.set_shader_parameter("sepia_amount", 0.88 if sepia else 0.0)
	_material.set_shader_parameter("dither_strength", 0.65 if dither else 0.0)
	_overlay.visible = sepia or dither
