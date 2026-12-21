extends Control
## Transient field navigation only. No visit, camera, or custody state.
const Route := preload("res://campaign/hist_01_frontages.gd")
const PAPER := Color("#12252d")
const TEXT := Color("#e8f2e9")
const GOLD := Color("#ffce74")
const MINT := Color("#9ae7cc")

var _sites: Array[Vector3] = []
var _lane := Rect2()
var _cursor := 0
var _pin := -1
var _cart := Vector3.ZERO
var _heading := Vector2.ZERO
var _private_skip_inert_keys := false
var _private_draw_count := 0
var _private_draw_usec := 0



func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	resized.connect(queue_redraw)


func begin(sites: Array[Vector3], lane: Rect2, cart: Vector3, aim_enu: Array, nearest: int) -> void:
	_sites = sites
	_lane = lane
	_cart = cart
	_heading = Vector2(aim_enu[0], -aim_enu[1]).normalized()
	_cursor = _pin if _pin >= 0 else nearest
	show()
	grab_focus()
	queue_redraw()


# The paper is painted by _draw only after begin has supplied sites.
func covers_world(viewport_rect: Rect2) -> bool:
	if _sites.is_empty() or PAPER.a != 1.0 or self_modulate.a != 1.0 or material != null \
			or use_parent_material or not get_global_transform_with_canvas().is_equal_approx(Transform2D.IDENTITY) \
			or not get_global_rect().encloses(viewport_rect):
		return false
	var part: Node = self
	while part is CanvasItem:
		if part.modulate.a != 1.0:
			return false
		part = part.get_parent()
	return true


func route_key(key: Key) -> void:
	var old_cursor := _cursor
	var old_pin := _pin
	match key:
		KEY_LEFT: _cursor = maxi(_cursor - 1, 0)
		KEY_RIGHT: _cursor = mini(_cursor + 1, _sites.size() - 1)
		KEY_ENTER, KEY_KP_ENTER: _pin = _cursor
		KEY_DELETE: _pin = -1
	if not _private_skip_inert_keys or old_cursor != _cursor or old_pin != _pin:
		queue_redraw()


func end() -> void:
	release_focus()
	hide()


func pin_hint(cart: Vector3, tolerance: float) -> String:
	if _pin < 0:
		return ""
	var dx := _sites[_pin].x - cart.x
	var direction := "alongside · stay on the cart lane" if absf(dx) <= tolerance else "%.1f m %s along the lane" % [absf(dx), "east" if dx > 0.0 else "west"]
	return "Scout pin: %s · %s" % [Route.FRONTAGES[_pin][0], direction]


static func world_to_card(xz: Vector2, world: Rect2, card: Rect2) -> Vector2:
	var scale := minf(card.size.x / world.size.x, card.size.y / world.size.y)
	return card.get_center() + (xz - world.get_center()) * scale


func _draw() -> void:
	if _sites.is_empty():
		return
	var t := Time.get_ticks_usec()
	_private_draw_count += 1
	var font := get_theme_default_font()
	var area := Rect2(Vector2(32, 128), Vector2(maxf(1, size.x - 64), maxf(1, size.y - 242)))
	var north := _lane.position.y
	for site in _sites:
		north = minf(north, site.z)
	var world := Rect2(Vector2(_lane.position.x - 7.0, north - 9.0),
		Vector2(_lane.size.x + 14.0, _lane.end.y - north + 18.0))
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	draw_string(font, Vector2(32, 45), "Commerce Street · Scout map", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, TEXT)
	draw_string(font, Vector2(32, 76), "N ↑   ·   Circles: frontages   ·   Strip: cart lane", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, TEXT)
	draw_string(font, Vector2(32, 103), "Cart E %.1f m   N %.1f m   ·   Arrow: camera heading" % [Route.ORIGIN_ENU[0] + _cart.x, Route.ORIGIN_ENU[1] - _cart.z], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MINT)
	var lane_start := world_to_card(_lane.position, world, area)
	var lane_end := world_to_card(_lane.end, world, area)
	draw_rect(Rect2(lane_start, lane_end - lane_start), Color("#39515a"))
	for i in _sites.size():
		var site := _sites[i]
		var point := world_to_card(Vector2(site.x, site.z), world, area)
		var stop := world_to_card(Vector2(site.x, _lane.position.y), world, area)
		var tint := GOLD if i == _cursor else TEXT
		draw_circle(point, 4.0 if i == _cursor else 2.5, tint)
		if area.size.x >= 620.0 or i == _cursor:
			draw_string(font, point + Vector2(-8, -10), str(Route.FRONTAGES[i][0]).right(2), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, tint)
		if i == _cursor or i == _pin:
			draw_line(point, stop, tint, 1.0)
			draw_circle(stop, 5.0, GOLD if i == _pin else TEXT, false, 1.5)
	var cart := world_to_card(Vector2(_cart.x, _cart.z), world, area)
	var tip := cart + _heading * 18.0
	draw_circle(cart, 4.5, MINT)
	draw_line(cart, tip, MINT, 2.0)
	draw_line(tip, tip - _heading.rotated(0.55) * 6.0, MINT, 2.0)
	draw_line(tip, tip - _heading.rotated(-0.55) * 6.0, MINT, 2.0)
	var pin_name := "none" if _pin < 0 else str(Route.FRONTAGES[_pin][0])
	draw_string(font, Vector2(32, size.y - 85), "Selected: %s     Scout pin: %s" % [Route.FRONTAGES[_cursor][0], pin_name], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, GOLD)
	draw_string(font, Vector2(32, size.y - 55), "←/→ select    Enter pin    Delete clear    M / Esc close", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, TEXT)
	draw_string(font, Vector2(32, size.y - 29), "Pins guide you to the lane. They do not record anything.", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, TEXT)
	_private_draw_usec += Time.get_ticks_usec() - t
