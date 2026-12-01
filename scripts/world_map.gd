extends Control

signal country_selected(country_id: String)
signal unit_selected(unit_id: String)
signal map_tapped(map_position: Vector2)
signal province_selected(province_id: String)

const MAP_SIZE := Vector2(1000.0, 500.0)

var _countries: Array = []
var _armies: Array = []
var _country_controllers: Dictionary = {}
var _provinces: Array = []
var _province_controllers: Dictionary = {}
var _frontlines: Array = []
var selected_province_id: String = ""
var selected_country_id: String = "GER"
var selected_unit_id: String = ""
var _zoom: float = 1.0
var _camera_offset := Vector2.ZERO
var _dragging: bool = false
var _drag_distance: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 230)
	queue_redraw()


func set_countries(value: Array) -> void:
	_countries = value
	queue_redraw()


func set_country_controllers(value: Dictionary) -> void:
	_country_controllers = value.duplicate(true)
	queue_redraw()


func set_provinces(value: Array, controllers: Dictionary, frontlines: Array) -> void:
	_provinces = value
	_province_controllers = controllers.duplicate(true)
	_frontlines = frontlines
	queue_redraw()


func set_selected_province(province_id: String) -> void:
	selected_province_id = province_id
	queue_redraw()


func set_armies(value: Array, selected_id: String) -> void:
	_armies = value
	selected_unit_id = selected_id
	queue_redraw()


func set_selected_country(country_id: String) -> void:
	selected_country_id = country_id
	queue_redraw()


func zoom_by(factor: float) -> void:
	_zoom = clampf(_zoom * factor, 0.65, 3.2)
	queue_redraw()


func reset_view() -> void:
	_zoom = 1.0
	_camera_offset = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#101b2a"))

	if size.x <= 1.0 or size.y <= 1.0:
		return

	for x in range(0, 1001, 100):
		draw_line(_map_to_screen(Vector2(x, 0)), _map_to_screen(Vector2(x, 500)), Color(0.35, 0.48, 0.58, 0.13), 1.0, true)
	for y in range(0, 501, 100):
		draw_line(_map_to_screen(Vector2(0, y)), _map_to_screen(Vector2(1000, y)), Color(0.35, 0.48, 0.58, 0.13), 1.0, true)

	_draw_landmasses()

	for country in _countries:
		var polygon := _polygon_from_data(country.get("polygon", []))
		if polygon.size() < 3:
			continue

		var country_id := str(country.get("id", ""))
		var controller_id := str(_country_controllers.get(country_id, country_id))
		var fill := Color.from_string(str(country.get("color", "#71869a")), Color("#71869a"))
		if controller_id != country_id:
			for controller_country in _countries:
				if str(controller_country.get("id", "")) == controller_id:
					fill = Color.from_string(str(controller_country.get("color", "#71869a")), fill)
					break
			fill = fill.darkened(0.08)
		if country_id == selected_country_id:
			fill = fill.lightened(0.22)

		var screen_polygon := _to_screen_polygon(polygon)
		draw_colored_polygon(screen_polygon, fill)
		var border := screen_polygon.duplicate()
		border.append(screen_polygon[0])
		var border_color := Color("#e1e8ed")
		var border_width := 1.0
		if controller_id != country_id:
			border_color = Color("#f0c77b")
			border_width = 2.0
		if country_id == selected_country_id:
			border_color = Color("#ffe4a3")
			border_width = 2.0
		draw_polyline(border, border_color, border_width, true)

		if _zoom >= 0.78:
			var label_point := Vector2.ZERO
			var raw_label: Array = country.get("label", [])
			if raw_label.size() >= 2:
				label_point = Vector2(float(raw_label[0]), float(raw_label[1]))
			else:
				for point in polygon:
					label_point += point
				label_point /= float(polygon.size())

			var font_size := clampi(roundi(12.0 * minf(_zoom, 1.35)), 9, 16)
			draw_string(
				ThemeDB.fallback_font,
				_map_to_screen(label_point) + Vector2(-24.0, 4.0),
				str(country.get("short", country.get("name", ""))),
				HORIZONTAL_ALIGNMENT_CENTER,
				58.0,
				font_size,
				Color("#f2f4f6")
			)

	_draw_provinces()
	_draw_frontlines()
	_draw_armies()


func _draw_provinces() -> void:
	for province in _provinces:
		if not province is Dictionary:
			continue

		var province_id := str(province.get("id", ""))
		var owner_id := str(province.get("country_id", ""))
		var controller_id := str(_province_controllers.get(province_id, owner_id))
		var polygon: PackedVector2Array = province.get("polygon_points", PackedVector2Array())
		if polygon.size() < 3:
			var raw_polygon: Array = province.get("polygon", [])
			polygon = _polygon_from_data(raw_polygon)
		if polygon.size() < 3:
			continue

		var screen_polygon := _to_screen_polygon(polygon)
		var border := screen_polygon.duplicate()
		border.append(screen_polygon[0])

		if controller_id != owner_id:
			var occupying_color := _country_color(controller_id)
			occupying_color.a = 0.34
			draw_colored_polygon(screen_polygon, occupying_color)

		var border_color := Color("#dce4e8", 0.58)
		var border_width := 1.0
		if province_id == selected_province_id:
			border_color = Color("#ffe4a3")
			border_width = 2.4
		draw_polyline(border, border_color, border_width, true)

		if _zoom >= 0.95:
			var center: Vector2 = province.get("center", Vector2.ZERO)
			var label := str(province.get("name", province_id))
			var label_text := label.replace("استان ", "")
			var label_position := _map_to_screen(center) + Vector2(-21.0, 3.0)
			draw_string(ThemeDB.fallback_font, label_position, label_text, HORIZONTAL_ALIGNMENT_CENTER, 72.0, 9, Color("#f1f3f5"))


func _draw_frontlines() -> void:
	for frontline in _frontlines:
		if not frontline is Dictionary:
			continue
		var point_a: Vector2 = frontline.get("from", Vector2.ZERO)
		var point_b: Vector2 = frontline.get("to", Vector2.ZERO)
		var screen_a := _map_to_screen(point_a)
		var screen_b := _map_to_screen(point_b)
		draw_line(screen_a, screen_b, Color(0.94, 0.48, 0.30, 0.9), 3.0, true)
		draw_circle((screen_a + screen_b) * 0.5, 3.5, Color("#ffd18b"))


func _country_color(country_id: String) -> Color:
	for country in _countries:
		if str(country.get("id", "")) == country_id:
			return Color.from_string(str(country.get("color", "#a0b0c0")), Color("#a0b0c0"))
	return Color("#a0b0c0")


func _draw_armies() -> void:
	for unit in _armies:
		if not unit is Dictionary or bool(unit.get("destroyed", false)):
			continue

		var unit_id := str(unit.get("id", ""))
		var position: Vector2 = unit.get("position", Vector2.ZERO)
		var point := _map_to_screen(position)
		var country_id := str(unit.get("country_id", ""))
		var country_color := Color("#d8e1e8")

		for country in _countries:
			if str(country.get("id", "")) == country_id:
				country_color = Color.from_string(str(country.get("color", "#d8e1e8")), Color("#d8e1e8"))
				break

		if bool(unit.get("moving", false)):
			var target: Vector2 = unit.get("target", position)
			draw_line(point, _map_to_screen(target), Color("#f0d18a", 0.78), 2.0, true)
			draw_circle(_map_to_screen(target), 7.0, Color(0.94, 0.79, 0.48, 0.18))
			draw_arc(_map_to_screen(target), 7.0, 0.0, TAU, 24, Color("#f0d18a"), 1.4, true)

		if unit_id == selected_unit_id:
			draw_circle(point, 19.0, Color(0.96, 0.83, 0.55, 0.24))
			draw_arc(point, 19.0, 0.0, TAU, 32, Color("#ffdf9a"), 2.0, true)

		draw_circle(point, 13.0, Color("#0a111b"))
		draw_circle(point, 10.0, country_color)
		draw_arc(point, 10.0, 0.0, TAU, 24, Color("#f0f3f5"), 1.2, true)
		if bool(unit.get("in_battle", false)):
			draw_circle(point + Vector2(8.0, -8.0), 4.5, Color("#f07865"))

		var unit_type := str(unit.get("type", "infantry"))
		var symbol := "T" if unit_type == "armor" else "I"
		draw_string(ThemeDB.fallback_font, point + Vector2(-4.0, 4.0), symbol, HORIZONTAL_ALIGNMENT_LEFT, 10.0, 10, Color("#14202c"))

		if _zoom >= 0.78:
			var label := str(unit.get("short", unit.get("name", "")))
			var label_rect := Rect2(point + Vector2(12.0, -9.0), Vector2(48.0, 18.0))
			draw_rect(label_rect, Color(0.04, 0.08, 0.13, 0.88))
			draw_string(ThemeDB.fallback_font, label_rect.position + Vector2(3.0, 13.0), label, HORIZONTAL_ALIGNMENT_LEFT, 44.0, 10, Color("#f0f3f6"))


func _draw_landmasses() -> void:
	var land_color := Color("#35483f")
	var coast_color := Color("#6a7c70")
	var shapes: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(48, 95), Vector2(100, 50), Vector2(205, 33), Vector2(300, 58), Vector2(350, 112), Vector2(319, 176), Vector2(260, 213), Vector2(198, 245), Vector2(140, 212), Vector2(95, 162), Vector2(62, 137)]),
		PackedVector2Array([Vector2(284, 264), Vector2(345, 257), Vector2(391, 300), Vector2(389, 364), Vector2(359, 433), Vector2(334, 480), Vector2(314, 423), Vector2(295, 350)]),
		PackedVector2Array([Vector2(420, 104), Vector2(485, 70), Vector2(580, 63), Vector2(684, 56), Vector2(790, 72), Vector2(912, 92), Vector2(968, 137), Vector2(922, 188), Vector2(860, 222), Vector2(790, 245), Vector2(700, 226), Vector2(628, 210), Vector2(565, 190), Vector2(500, 177), Vector2(449, 187)]),
		PackedVector2Array([Vector2(449, 207), Vector2(513, 195), Vector2(574, 229), Vector2(584, 291), Vector2(558, 369), Vector2(518, 439), Vector2(485, 401), Vector2(457, 323), Vector2(438, 257)]),
		PackedVector2Array([Vector2(798, 354), Vector2(855, 341), Vector2(920, 361), Vector2(952, 396), Vector2(922, 436), Vector2(865, 448), Vector2(816, 421)]),
		PackedVector2Array([Vector2(440, 483), Vector2(560, 478), Vector2(650, 485), Vector2(740, 481), Vector2(840, 489)])
	]

	for shape in shapes:
		_draw_map_polygon(shape, land_color, coast_color, 1.2)


func _draw_map_polygon(map_points: PackedVector2Array, fill: Color, outline: Color, line_width: float) -> void:
	var screen_points := _to_screen_polygon(map_points)
	if screen_points.size() < 3:
		return
	draw_colored_polygon(screen_points, fill)
	var closed := screen_points.duplicate()
	closed.append(screen_points[0])
	draw_polyline(closed, outline, line_width, true)


func _polygon_from_data(raw_points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for raw_point in raw_points:
		if raw_point is Array and raw_point.size() >= 2:
			result.append(Vector2(float(raw_point[0]), float(raw_point[1])))
	return result


func _to_screen_polygon(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(_map_to_screen(point))
	return result


func _map_to_screen(point: Vector2) -> Vector2:
	var scale := _unit_scale()
	var map_pixel_size := MAP_SIZE * scale
	var origin := (size - map_pixel_size) * 0.5
	return origin + (point + _camera_offset) * scale


func _screen_to_map(point: Vector2) -> Vector2:
	var scale := _unit_scale()
	var origin := (size - MAP_SIZE * scale) * 0.5
	return ((point - origin) / scale) - _camera_offset


func _unit_scale() -> float:
	var fit_scale := minf(size.x / MAP_SIZE.x, size.y / MAP_SIZE.y)
	return maxf(fit_scale, 0.001) * _zoom


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_by(1.12)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_by(0.89)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_drag_distance = 0.0
			else:
				_dragging = false
				if _drag_distance < 8.0:
					_handle_map_tap(event.position)
			accept_event()

	elif event is InputEventMouseMotion and _dragging:
		_pan(event.relative)
		_drag_distance += event.relative.length()
		accept_event()

	elif event is InputEventScreenTouch:
		if event.pressed:
			_dragging = true
			_drag_distance = 0.0
		else:
			_dragging = false
			if _drag_distance < 10.0:
				_handle_map_tap(event.position)
		accept_event()

	elif event is InputEventScreenDrag:
		if _dragging:
			_pan(event.relative)
			_drag_distance += event.relative.length()
		accept_event()

	elif event is InputEventMagnifyGesture:
		zoom_by(event.factor)
		accept_event()


func _pan(screen_delta: Vector2) -> void:
	_camera_offset += screen_delta / _unit_scale()
	_camera_offset.x = clampf(_camera_offset.x, -420.0, 420.0)
	_camera_offset.y = clampf(_camera_offset.y, -260.0, 260.0)
	queue_redraw()


func _handle_map_tap(screen_point: Vector2) -> void:
	var map_point := _screen_to_map(screen_point)

	for index in range(_armies.size() - 1, -1, -1):
		var unit: Dictionary = _armies[index]
		if bool(unit.get("destroyed", false)):
			continue
		var unit_position: Vector2 = unit.get("position", Vector2.ZERO)
		if _map_to_screen(unit_position).distance_to(screen_point) <= 21.0:
			unit_selected.emit(str(unit.get("id", "")))
			return

	if not selected_unit_id.is_empty():
		map_tapped.emit(map_point)
		return

	for index in range(_provinces.size() - 1, -1, -1):
		var province: Dictionary = _provinces[index]
		var province_id := str(province.get("id", ""))
		var polygon: PackedVector2Array = province.get("polygon_points", PackedVector2Array())
		if polygon.is_empty():
			polygon = _polygon_from_data(province.get("polygon", []))
		if province_id.is_empty() or polygon.size() < 3:
			continue
		if Geometry2D.is_point_in_polygon(map_point, polygon):
			selected_province_id = province_id
			province_selected.emit(province_id)
			queue_redraw()
			return

	for index in range(_countries.size() - 1, -1, -1):
		var country: Dictionary = _countries[index]
		var polygon := _polygon_from_data(country.get("polygon", []))
		if polygon.size() >= 3 and Geometry2D.is_point_in_polygon(map_point, polygon):
			var country_id := str(country.get("id", ""))
			if not country_id.is_empty():
				selected_country_id = country_id
				country_selected.emit(country_id)
				queue_redraw()
				return

	map_tapped.emit(map_point)
